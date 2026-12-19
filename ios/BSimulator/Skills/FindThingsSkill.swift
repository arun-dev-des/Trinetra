import UIKit

/// Find my things: remembers what the camera sees while you record, on the phone and offline.
/// Ask for anything: "where are my scissors?" It shows the photo and says when that was.
/// Tap: next match. Double tap: what is stored. Long press: how it works.
/// Say "forget everything" to erase it.
///
/// Two models share the work. MobileCLIP ranks every stored photo in milliseconds but always finds something.
/// Moondream then looks at the top few, about 4 seconds each, and says whether the thing is really there.
///
/// With the online switch on, Claude checks the top three first and also says where the thing is. Photos that
/// look like an ID or bank card are never sent. If there's no network or no answer, Moondream does the work.
final class FindThingsSkill: Skill, ObservableObject {
    let name = "Ask"
    let summary = "Finds things in what you recorded, on the phone. Ask where anything is. Tap for the next match."
    let framesPerSecond = 4.0

    /// How sure Moondream must be before the skill says "found".
    static let sure: Float = 0.8

    // What the Ask tab shows. Everything here is also spoken.
    enum Phase: Equatable { case idle, searching(String), found, maybe, missing, noMore, failed(String) }
    struct Answer { let image: UIImage?; let place: String; let time: Date; let number: Int; let total: Int }
    @Published private(set) var phase = Phase.idle
    @Published private(set) var answer: Answer?
    @Published private(set) var thing = ""
    /// True until the stored photos are loaded.
    @Published private(set) var memoryLoading = true
    @Published private(set) var ready = false
    @Published private(set) var stored = 0
    /// Set while "forget everything" waits for a tap.
    @Published private(set) var forgetAsked: Date?
    /// The last few things asked for, newest first.
    @Published private(set) var recent = UserDefaults.standard.stringArray(forKey: "ask.recent") ?? []
    /// Asked while still starting up.
    private var pending: String?

    private var memory: SightMemory?
    private var moondream: Moondream?
    private var search: Task<Void, Never>?
    private var loading = false
    private var busy = false
    private var best: (frame: Frame, sharpness: Double)?
    private var windowStart = Date()

    private var matches: [SightMemory.Match] = []
    private var confirmed: Set<Int> = []
    /// The newest frame of the recording.
    private var last: Frame?
    /// Possible sightings of the B Tag asked for, until they have been checked.
    private var unsure: Set<Int> = []
    private var rejected: Set<Int> = []
    private var places: [Int: String] = [:]
    private var lastHint = Date.distantPast
    private var gaveUp = false
    private var current = 0

    private var looked = 0, replaced = 0, milliseconds = 0.0

    func onStart(_ g: Glasses) {
        if Online.isOn, let online = Online() { Task { await online.warm() } }
        guard memory == nil, !loading else { return }
        loading = true
        let started = Date()
        Task {
            do {
                let memory = try await Task.detached(priority: .userInitiated) {
                    try SightMemory(clip: Clip(), folder: .documentsDirectory.appending(path: "memory"))
                }.value
                _ = try? await memory.search("keys")  // loads the word model, so the first question is quick
                self.memory = memory
                stored = await memory.count
                g.log(String(format: "Memory ready in %.1f s: %d views stored.", Date().timeIntervalSince(started), await memory.count))
            } catch {
                g.log("Memory failed to load: \(error.localizedDescription)")
                g.say("My memory didn't load, so I can't find things.")
            }
            memoryLoading = false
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
            ready = memory != nil
            let asked = pending
            pending = nil
            if let asked { find(asked, g) } else if ready { g.say("Ask me where anything is.") }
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

    /// While recording, keeps the sharpest frame of each second. A hot phone slows down unless it has B Tags to look for, then stops watching.
    func onFrame(_ frame: Frame, _ g: Glasses) {
        guard !g.recorder.stopping else { return }  // `finishWatching` takes the last frame
        guard g.recorder.session != nil else {
            best = nil
            last = nil
            return
        }
        guard let memory, search == nil else { return }  // looking things up needs the whole phone
        let heat = ProcessInfo.processInfo.thermalState
        guard heat != .critical else { return }

        last = frame
        let sharpness = frame.sharpness
        if best == nil || sharpness > best!.sharpness { best = (frame, sharpness) }
        guard !busy, frame.time.timeIntervalSince(windowStart) >= (heat == .serious && g.tagger.matcher == nil ? 4 : 1), let keep = best else { return }
        windowStart = frame.time
        best = nil
        Task { await look(at: keep.frame, memory, g) }
    }

    /// Looks at the frame still waiting when a recording ends. People often stop just after showing the thing.
    func finishWatching(_ g: Glasses) async {
        for _ in 0..<120 where busy { try? await Task.sleep(for: .milliseconds(50)) }
        let waiting = [best?.frame, last].compactMap { $0 }
        best = nil
        last = nil
        guard !busy, let memory else { return }
        // The very last frame too: an earlier one may be sharper but not show the thing yet.
        for (i, frame) in waiting.enumerated() where i == 0 || frame.time != waiting[0].time { await look(at: frame, memory, g) }
    }

    private func look(at frame: Frame, _ memory: SightMemory, _ g: Glasses) async {
        busy = true
        defer { busy = false }
        let started = Date()
        do {
            let vectors = try await memory.embed(frame.pixelBuffer)
            let hits = g.tagger.matcher?.hits(in: vectors) ?? []
            if g.recorder.looked(frame, hits, g) {
                if try await memory.add(frame.pixelBuffer, vectors, at: frame.time, keeping: g.tagger.lastSightings(except: hits)) == .replaced { replaced += 1 }
                g.tagger.saw(hits, view: SightMemory.id(at: frame.time), g)
            }
            looked += 1
            let count = await memory.count
            if count != stored { stored = count }
            milliseconds += Date().timeIntervalSince(started) * 1000
            if looked == 5 || looked % 60 == 0 { await logStats(memory, g) }
        } catch {
            g.log("Couldn't store a view: \(error.localizedDescription)")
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
        if lower.contains("forget everything") {
            forgetAsked = Date()
            return g.say("Tap to erase everything I've seen. This can't be undone.")
        }
        if let thing = Self.thing(in: lower) { return find(thing, g) }
        // Half-heard, like "baddest pain medicine": a short phrase that names a common thing is still a question.
        let words = lower.split { !$0.isLetter }.map(String.init)
        guard words.count <= 4, search == nil else { return }
        if let thing = Self.common.first(where: { " \(words.joined(separator: " ")) ".contains(" \($0) ") }) { return find(thing, g) }
        // At most once a minute, so other people's talk doesn't set it off.
        guard Date().timeIntervalSince(lastHint) > 60 else { return }
        lastHint = Date()
        g.say("Ask me where something is.")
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

    /// Stops looking, or closes the answer.
    func dismiss(_ g: Glasses) {
        search?.cancel()
        search = nil
        pending = nil
        matches = []
        answer = nil
        phase = .idle
        g.show(nil)
    }

    func find(_ thing: String, _ g: Glasses) {
        self.thing = thing
        answer = nil
        recent = Array(([thing] + recent.filter { $0 != thing }).prefix(6))
        UserDefaults.standard.set(recent, forKey: "ask.recent")
        guard !loading else {
            pending = thing
            phase = .searching("Starting up…")
            return g.say("One moment, I'm starting up.")
        }
        guard let memory else {
            phase = .failed("My memory didn't load. Close the app and open it again.")
            return g.say("My memory didn't load, so I can't find things.")
        }
        phase = .searching("Going through \(Recording.count(stored, "photo"))…")
        matches = []
        confirmed = []
        rejected = []
        unsure = []
        places = [:]
        gaveUp = false
        lastHint = Date()
        current = -1
        g.show(nil)
        run(g) {
            let started = Date()
            let found = try await memory.search(thing)
            guard !Task.isCancelled else { return }
            g.log("Search \"\(thing)\" in \(Int(Date().timeIntervalSince(started) * 1000)) ms: "
                  + found.map { String(format: "%.3f %@", $0.score, $0.time.formatted(date: .omitted, time: .standard)) }.joined(separator: " | "))
            guard !found.isEmpty else {
                if let tag = g.tagger.tag(named: thing) {
                    self.phase = .failed("Your \(tag.name) didn't come into view in a recording yet.")
                    return g.say("I haven't seen your \(tag.name) in a recording yet.")
                }
                self.phase = .failed("Nothing is recorded yet. Open Record and press the red button first.")
                return g.say("Nothing is recorded yet. Say start recording first.")
            }
            self.matches = found
            if await self.useTag(memory, g) { return self.showSighting(g) }
            if self.moondream != nil || Online.isOn { g.say("Let me check.") }
            await self.askOnline(g)
            guard !Task.isCancelled else { return }
            try await self.showNext(g)
        }
    }

    /// For a B Tag, puts the times it was seen first, newest first. True if it was surely seen.
    private func useTag(_ memory: SightMemory, _ g: Glasses) async -> Bool {
        guard let tag = g.tagger.tag(named: thing) else { return false }
        let kept = await memory.ids
        var seen: [TagSkill.Sighting] = []
        for sighting in tag.sightings.reversed() where kept.contains(sighting.view) {
            // One photo per minute is enough; "Not there" should go to another time, not the same second.
            if !seen.contains(where: { $0.sure == sighting.sure && abs($0.time.timeIntervalSince(sighting.time)) < 60 }) { seen.append(sighting) }
        }
        seen = Array(seen.filter(\.sure).prefix(6)) + seen.filter { !$0.sure }.prefix(3)
        guard !seen.isEmpty else { return false }
        let ids = Set(seen.map(\.view))
        matches = seen.map { SightMemory.Match(id: $0.view, time: $0.time, score: $0.score, region: Clip.regions[$0.region], looksLikeCard: false) } + matches.filter { !ids.contains($0.id) }
        confirmed = Set(seen.filter(\.sure).map(\.view))
        unsure = Set(seen.filter { !$0.sure }.map(\.view))
        g.log("B Tag \"\(tag.name)\": \(confirmed.count) sure and \(seen.count - confirmed.count) unsure sightings")
        return !confirmed.isEmpty
    }

    private func showSighting(_ g: Glasses) {
        current = 0
        present(g)
    }

    /// How sure Moondream is that the thing is in this stored view. Nil if it can't say.
    func check(_ thing: String, view: Int, region: Int) async -> Float? {
        guard let memory, let moondream, let photo = CIImage(contentsOf: memory.photo(view)) else { return nil }
        return try? await moondream.sees(thing, in: photo, region: Clip.regions[region])
    }

    var memoryReady: Bool { memory != nil }

    /// The next match, for when the thing isn't where the last photo showed it.
    func next(_ g: Glasses) {
        guard !matches.isEmpty else { return g.say("Ask me where something is.") }
        guard search == nil else { return g.say("Still checking.") }
        run(g) { try await self.showNext(g) }
    }

    /// Goes down the matches to the next one Moondream is sure about. Stopping at the first is more accurate
    /// than hunting for a newer photo: weaker matches bring more mistakes than news.
    /// If none is real, says so; after that, taps show the closest photos unchecked.
    private func showNext(_ g: Glasses) async throws {
        guard let memory else { return }
        let asked = Date()
        var reassured = false
        if let next = matches.indices.first(where: { $0 > current && confirmed.contains(matches[$0].id) }) {
            current = next
            return present(g)
        }
        if let moondream, !gaveUp {
            for i in matches.indices where i > current && !rejected.contains(matches[i].id) {
                if !unsure.contains(matches[i].id), showUnsure(g) { return }
                guard let photo = CIImage(contentsOf: memory.photo(matches[i].id)) else { continue }
                phase = .searching("Checking photo \(i + 1) of \(matches.count)…")
                if !reassured, Date().timeIntervalSince(asked) > 8 {
                    reassured = true
                    g.say("Still looking.")
                }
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
            if showUnsure(g) { return }
            if !confirmed.isEmpty {
                current = matches.count
                phase = .noMore
                return g.say("I'm not sure about any other photo of \(thing).")
            }
            gaveUp = true
            phase = .missing
            return g.say("I don't think I've seen \(Moondream.withArticle(thing)). Tap to see the closest photos.")
        }
        guard current + 1 < matches.count else {
            phase = .noMore
            return g.say("That was the last match for \(thing).")
        }
        current += 1
        present(g)
    }

    /// Moondream wasn't sure about any possible sighting of a B Tag. Those still look more like the tag photos
    /// than other photos match its name, so the best one is shown as "might be it". Once per question.
    private func showUnsure(_ g: Glasses) -> Bool {
        let left = unsure.subtracting(rejected)
        unsure = []
        guard confirmed.isEmpty, let i = matches.indices.filter({ left.contains(matches[$0].id) }).max(by: { matches[$0].score < matches[$1].score }) else { return false }
        current = i
        present(g)
        return true
    }

    /// Online only: lets Claude look at the best three photos that may leave the phone, and puts the ones it is sure of first.
    private func askOnline(_ g: Glasses) async {
        guard Online.isOn else { return }
        guard g.online else { return g.log("Online check skipped: no network.") }
        guard !PrivacyGuard.isPrivate(thing: thing) else { return g.log("Guard: this question stays on the phone.") }
        guard let memory, let online = Online() else { return g.log("Online check isn't set up on this phone.") }
        phase = .searching("Checking online…")
        let top = matches.prefix(3), started = Date()
        let (ids, photos, kept) = await Task.detached(priority: .userInitiated) {
            var ids: [Int] = [], photos: [Data] = [], kept: [String] = []
            for match in top {
                guard let photo = CIImage(contentsOf: memory.photo(match.id)) else { continue }
                if let reason = match.looksLikeCard ? "looks like a card" : PrivacyGuard.reason(photo: photo) { kept.append(reason); continue }
                if let small = Online.shrink(photo) { ids.append(match.id); photos.append(small) }
            }
            return (ids, photos, kept)
        }.value
        g.log(String(format: "Guard: %d of %d photos may go online (%.1f s)%@", ids.count, top.count, Date().timeIntervalSince(started),
                     kept.isEmpty ? "." : ". Kept on the phone: \(kept.joined(separator: ", "))."))
        guard !ids.isEmpty, !Task.isCancelled else { return }
        do {
            let sent = Date()
            let answer = try await online.look(for: thing, in: photos)
            guard !Task.isCancelled else { return }
            g.log(String(format: "Claude: %@ in %.1f s (model %.1f s, about $%.3f, trace %@)",
                         answer.photos.map { "\($0.present ? "yes" : "no") \($0.sure)%" }.joined(separator: " | "),
                         Date().timeIntervalSince(sent), Double(answer.ms) / 1000, answer.usd, answer.trace))
            var sure: [Int: Int] = [:]
            for (id, verdict) in zip(ids, answer.photos) where Float(verdict.sure) >= Self.sure * 100 {
                if verdict.present {
                    confirmed.insert(id)
                    sure[id] = verdict.sure
                    places[id] = String(verdict.place.trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines)).prefix(90))
                } else {
                    rejected.insert(id)
                }
            }
            let found = matches.filter { sure[$0.id] != nil }.sorted { sure[$0.id]! > sure[$1.id]! }
            matches = found + matches.filter { sure[$0.id] == nil }
        } catch {
            g.log("Online check failed (\(error.localizedDescription)). Checking on the phone.")
        }
    }

    private func run(_ g: Glasses, _ work: @escaping @MainActor () async throws -> Void) {
        search?.cancel()
        search = Task {
            do { try await work() } catch {
                guard !Task.isCancelled else { return }
                phase = .failed("The search didn't work. Try again.")
                g.log("Search failed: \(error.localizedDescription)")
                g.say("The search didn't work. Try again.")
            }
            if !Task.isCancelled { search = nil }
        }
    }

    private func present(_ g: Glasses) {
        guard let memory else { return }
        let match = matches[current], ago = Self.ago(match.time)
        let image = Self.picture(memory.photo(match.id), region: match.region)
        answer = Answer(image: image, place: places[match.id] ?? "", time: match.time, number: current + 1, total: matches.count)
        phase = confirmed.contains(match.id) ? .found : .maybe
        g.show(image,
               caption: "\(thing) · match \(current + 1) of \(matches.count) · \(ago) · score \(String(format: "%.3f", match.score))")
        if let place = places[match.id], !place.isEmpty { return g.say("\(thing.capitalizedFirst): \(place). Seen \(ago). Tap if it isn't there.") }
        g.say(confirmed.contains(match.id) ? "\(thing.capitalizedFirst): seen \(ago). Tap if it isn't there." : "This might be it, \(ago). Tap for the next one.")
    }

    private func describeMemory(_ g: Glasses) {
        guard let memory else { return g.say("I'm still starting up.") }
        Task {
            let count = await memory.count
            guard count > 0, let oldest = await memory.oldest else { return g.say("Nothing is recorded yet.") }
            g.say("\(count) views stored. The oldest is from \(Self.ago(oldest)).")
        }
    }

    func cancelForget() { forgetAsked = nil }

    func forget(_ g: Glasses) {
        guard let memory else { return }
        forgetAsked = nil
        dismiss(g)
        Task {
            await memory.forgetEverything()
            stored = 0
            g.tagger.forgetSightings(g)
            g.say("Erased.")
        }
    }

    // MARK: - Helpers

    /// Things people lose. Used to understand half-heard questions and to help speech recognition.
    static let common = ["keys", "key", "medicine", "medicines", "tablet", "tablets", "inhaler", "scissors", "wallet", "money", "helmet", "glasses", "spectacles",
                         "band-aid", "bandage", "bandages", "earphones", "charger", "watch", "umbrella", "phone", "remote", "water bottle", "laptop", "bag"]
    static let hints = common.map { "Where \($0.hasSuffix("s") ? "are" : "is") my \($0)?" } + ["start recording", "stop recording", "forget everything"]

    private static let triggers: Set<String> = ["where", "where's", "find", "seen", "lost", "looking", "search", "kept", "keep"]
    private static let fillers: Set<String> = [
        "where", "where's", "is", "are", "was", "were", "did", "do", "does", "have", "has", "had", "can", "can't", "could", "cannot", "you", "i", "i've", "i'm", "we", "he", "she",
        "my", "the", "a", "an", "our", "his", "her", "that", "this", "those", "these", "any", "some", "find", "seen", "see", "saw", "lost", "look", "looking", "search", "for",
        "keep", "kept", "leave", "left", "put", "go", "gone", "last", "remember", "know", "tell", "me", "show", "please", "hey", "okay", "ok", "so", "and", "to", "at",
        "anywhere", "somewhere", "today", "yesterday", "now", "it", "been", "be", "they", "them", "as", "there", "here", "again", "forgot", "forget", "then",
    ]

    /// "Yeah, I forgot. Do you remember where I kept my water bottle?" -> "water bottle". Nil if it isn't a question about a thing.
    static func thing(in text: String) -> String? {
        text.split { ".?!".contains($0) }.compactMap { named(in: String($0)) }.last
    }

    private static func named(in sentence: String) -> String? {
        var words = sentence.lowercased().replacingOccurrences(of: "’", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }.map(String.init)
        // "Where is my" is often misheard: "what is my water bottle", "but is my water bottle".
        if words.count > 3, ["what", "but", "when", "wear", "were", "with"].contains(words[0]), ["is", "are"].contains(words[1]), words[2] == "my" { words[0] = "where" }
        // Usually the name comes after "where" or "find". If nothing does ("my keys, where are they"), look at the whole sentence.
        let starts = [words.lastIndex { ["where", "where's"].contains($0) }, words.lastIndex(where: triggers.contains)].compactMap { $0 }
        guard !starts.isEmpty else { return nil }
        return starts.map { name(in: words[($0 + 1)...]) }.first { $0 != nil } ?? name(in: words[...])
    }

    /// The words left after taking "is my", "did you see the" and the like off both ends.
    private static func name(in words: ArraySlice<String>) -> String? {
        var words = words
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
