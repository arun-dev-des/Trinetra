import UIKit

/// Find my things: while on, remembers what the camera sees, on the phone and offline.
/// Ask for anything: "where are my scissors?" It shows the photo and says when that was.
/// Tap: next match. Double tap: what is stored. Long press: how it works.
/// Say "pause memory", "resume memory" or "forget everything".
///
/// Two models share the work. MobileCLIP ranks every stored photo in milliseconds but always finds something.
/// Moondream then looks at the top few, about 4 seconds each, and says whether the thing is really there.
final class FindThingsSkill: Skill {
    let name = "Find my things"
    let summary = "Remembers what the camera sees, on the phone. Ask where anything is. Tap for the next match. Say pause memory to stop watching."
    let framesPerSecond = 4.0

    /// How sure Moondream must be before the skill says "found".
    static let sure: Float = 0.8

    private var memory: SightMemory?
    private var moondream: Moondream?
    private var search: Task<Void, Never>?
    private var loading = false
    private var paused = false
    private var busy = false
    private var best: (frame: Frame, sharpness: Double)?
    private var windowStart = Date()

    private var thing = ""
    private var matches: [SightMemory.Match] = []
    private var confirmed: Set<Int> = []
    private var gaveUp = false
    private var current = 0
    private var forgetAsked: Date?

    private var looked = 0, replaced = 0, milliseconds = 0.0

    func onStart(_ g: Glasses) {
        g.say("Find my things. I'm watching. Ask me where anything is.")
        guard memory == nil, !loading else { return }
        loading = true
        let started = Date()
        Task {
            do {
                let memory = try await Task.detached(priority: .userInitiated) {
                    try SightMemory(clip: Clip(), folder: .documentsDirectory.appending(path: "memory"))
                }.value
                self.memory = memory
                g.log(String(format: "Memory ready in %.1f s: %d views stored.", Date().timeIntervalSince(started), await memory.count))
            } catch {
                g.log("Memory failed to load: \(error.localizedDescription)")
                g.say("My memory didn't load, so I can't find things.")
            }
            if Moondream.isInstalled {
                let started = Date()
                do {
                    moondream = try await Task.detached(priority: .userInitiated) {
                        try Moondream(text: Moondream.folder.appending(path: Moondream.textFile),
                                      vision: Moondream.folder.appending(path: Moondream.visionFile))
                    }.value
                    g.log(String(format: "Moondream ready in %.1f s.", Date().timeIntervalSince(started)))
                } catch {
                    g.log(error.localizedDescription)
                }
            } else {
                g.log("Moondream isn't on this phone, so answers are unchecked.")
            }
            loading = false
        }
    }

    func onStop(_ g: Glasses) {
        search?.cancel()
        search = nil
        best = nil
        matches = []
        g.show(nil)
    }

    // MARK: - Watching

    /// Keeps the sharpest frame of each second. A hot phone slows down, then stops watching.
    func onFrame(_ frame: Frame, _ g: Glasses) {
        guard let memory, !paused, search == nil else { return }  // looking things up needs the whole phone
        let heat = ProcessInfo.processInfo.thermalState
        guard heat != .critical else { return }

        let sharpness = frame.sharpness
        if best == nil || sharpness > best!.sharpness { best = (frame, sharpness) }
        guard !busy, frame.time.timeIntervalSince(windowStart) >= (heat == .serious ? 4 : 1), let keep = best else { return }
        windowStart = frame.time
        best = nil
        busy = true
        Task {
            let started = Date()
            do {
                if try await memory.add(keep.frame.pixelBuffer, at: keep.frame.time) == .replaced { replaced += 1 }
                looked += 1
                milliseconds += Date().timeIntervalSince(started) * 1000
                if looked == 5 || looked % 60 == 0 { await logStats(memory, g) }
            } catch {
                g.log("Couldn't store a view: \(error.localizedDescription)")
            }
            busy = false
        }
    }

    private func logStats(_ memory: SightMemory, _ g: Glasses) async {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let heat = ["normal", "warm", "hot", "critical"][min(ProcessInfo.processInfo.thermalState.rawValue, 3)]
        g.log(String(format: "Looked at %d views, %d stored, %d repeats replaced. %.0f ms per view. Battery %d%%, heat %@.",
                     looked, await memory.count, replaced, milliseconds / Double(looked), Int(UIDevice.current.batteryLevel * 100), heat))
    }

    // MARK: - Asking

    func onSpeech(_ text: String, _ g: Glasses) {
        let lower = text.lowercased()
        if lower.contains("pause memory") || lower.contains("stop watching") {
            paused = true
            best = nil
            return g.say("Paused. I'm not storing anything. Say resume memory to go on.")
        }
        if lower.contains("resume memory") || lower.contains("start watching") {
            paused = false
            return g.say("Watching again.")
        }
        if lower.contains("forget everything") {
            forgetAsked = Date()
            return g.say("Tap to erase everything I've seen. This can't be undone.")
        }
        guard let thing = Self.thing(in: lower) else { return }
        find(thing, g)
    }

    func onTap(_ tap: Tap, _ g: Glasses) {
        let erase = forgetAsked.map { Date().timeIntervalSince($0) < 15 } ?? false
        forgetAsked = nil
        switch tap {
        case .single where erase: forget(g)
        case .single: next(g)
        case .double: describeMemory(g)
        case .long: g.say(summary)
        }
    }

    private func find(_ thing: String, _ g: Glasses) {
        guard let memory else { return g.say("I'm still starting up. Ask again in a moment.") }
        self.thing = thing
        matches = []
        confirmed = []
        gaveUp = false
        current = -1
        g.show(nil)
        run(g) {
            let started = Date()
            let found = try await memory.search(thing)
            guard !Task.isCancelled else { return }
            g.log("Search \"\(thing)\" in \(Int(Date().timeIntervalSince(started) * 1000)) ms: "
                  + found.map { String(format: "%.3f %@", $0.score, $0.time.formatted(date: .omitted, time: .standard)) }.joined(separator: " | "))
            guard !found.isEmpty else { return g.say("I haven't stored anything yet. Look around first.") }
            self.matches = found
            if self.moondream != nil { g.say("Let me check.") }
            try await self.showNext(g)
        }
    }

    private func next(_ g: Glasses) {
        guard !matches.isEmpty else { return g.say("Ask me where something is.") }
        guard search == nil else { return g.say("Still checking.") }
        run(g) { try await self.showNext(g) }
    }

    /// Goes down the matches to the next one Moondream is sure about. Stopping at the first is more accurate
    /// than hunting for a newer photo: weaker matches bring more mistakes than news.
    /// If none is real, says so; after that, taps show the closest photos unchecked.
    private func showNext(_ g: Glasses) async throws {
        guard let memory else { return }
        if let moondream, !gaveUp {
            for i in matches.indices where i > current {
                guard let photo = CIImage(contentsOf: memory.photo(matches[i].id)) else { continue }
                let started = Date()
                let chance = try await moondream.sees(thing, in: photo, region: matches[i].region)
                guard !Task.isCancelled else { return }
                g.log(String(format: "Moondream: %@ at %@? %.0f%% (%.1f s)", thing, matches[i].time.formatted(date: .omitted, time: .standard),
                             chance * 100, Date().timeIntervalSince(started)))
                guard chance >= Self.sure else { continue }
                current = i
                confirmed.insert(matches[i].id)
                return present(g)
            }
            if !confirmed.isEmpty {
                current = matches.count
                return g.say("I'm not sure about any other photo of \(thing).")
            }
            gaveUp = true
            return g.say("I don't think I've seen \(Moondream.withArticle(thing)). Tap to see the closest photos.")
        }
        guard current + 1 < matches.count else { return g.say("That was the last match for \(thing).") }
        current += 1
        present(g)
    }

    private func run(_ g: Glasses, _ work: @escaping @MainActor () async throws -> Void) {
        search?.cancel()
        search = Task {
            do { try await work() } catch {
                g.log("Search failed: \(error.localizedDescription)")
                g.say("The search didn't work. Try again.")
            }
            if !Task.isCancelled { search = nil }
        }
    }

    private func present(_ g: Glasses) {
        guard let memory else { return }
        let match = matches[current], ago = Self.ago(match.time)
        g.show(Self.picture(memory.photo(match.id), region: match.region),
               caption: "\(thing) · match \(current + 1) of \(matches.count) · \(ago) · score \(String(format: "%.3f", match.score))")
        g.say(confirmed.contains(match.id) ? "\(thing.capitalizedFirst): seen \(ago). Tap if it isn't there." : "This might be it, \(ago). Tap for the next one.")
    }

    private func describeMemory(_ g: Glasses) {
        guard let memory else { return g.say("I'm still starting up.") }
        Task {
            let count = await memory.count
            guard count > 0, let oldest = await memory.oldest else { return g.say("I haven't stored anything yet.") }
            g.say("\(count) views stored. The oldest is from \(Self.ago(oldest)).\(paused ? " Memory is paused." : "")")
        }
    }

    private func forget(_ g: Glasses) {
        guard let memory else { return }
        search?.cancel()
        search = nil
        matches = []
        g.show(nil)
        Task {
            await memory.forgetEverything()
            g.say("Erased.")
        }
    }

    // MARK: - Helpers

    private static let triggers: Set<String> = ["where", "where's", "find", "seen", "lost", "looking", "search", "kept", "keep"]
    private static let fillers: Set<String> = [
        "where", "where's", "is", "are", "was", "were", "did", "do", "does", "have", "has", "had", "can", "can't", "could", "cannot", "you", "i", "i've", "i'm", "we", "he", "she",
        "my", "the", "a", "an", "our", "his", "her", "that", "this", "those", "these", "any", "some", "find", "seen", "see", "saw", "lost", "look", "looking", "search", "for",
        "keep", "kept", "leave", "left", "put", "go", "gone", "last", "remember", "know", "tell", "me", "show", "please", "hey", "okay", "ok", "so", "and", "to", "at",
        "anywhere", "somewhere", "today", "yesterday", "now", "it", "been", "be",
    ]

    /// "Do you remember where I kept my water bottle?" -> "water bottle". Nil if it isn't a question about a thing.
    static func thing(in text: String) -> String? {
        var words = text.lowercased().replacingOccurrences(of: "’", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }.map(String.init)
        guard words.contains(where: triggers.contains) else { return nil }
        while let first = words.first, fillers.contains(first) { words.removeFirst() }
        while let last = words.last, fillers.contains(last) { words.removeLast() }
        return words.isEmpty || words.count > 6 ? nil : words.joined(separator: " ")
    }

    static func ago(_ date: Date) -> String {
        if Date().timeIntervalSince(date) < 60 { return "just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    /// The stored photo with the part that matched outlined.
    private static func picture(_ url: URL, region: CGRect) -> UIImage? {
        guard let photo = UIImage(contentsOfFile: url.path) else { return nil }
        let size = CGSize(width: 540, height: 540 * photo.size.height / photo.size.width)
        return UIGraphicsImageRenderer(size: size).image { _ in
            photo.draw(in: CGRect(origin: .zero, size: size))
            UIColor.systemYellow.setStroke()
            let box = UIBezierPath(rect: CGRect(x: region.minX * size.width, y: region.minY * size.height,
                                                width: region.width * size.width, height: region.height * size.height).insetBy(dx: 3, dy: 3))
            box.lineWidth = 6
            box.stroke()
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
