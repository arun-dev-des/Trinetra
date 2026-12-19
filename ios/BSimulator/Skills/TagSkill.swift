import CoreImage
import UIKit

/// B Tag: show the glasses a thing and name it ("remember my keys"). While recording, they look out for it.
///
/// Files, on the phone only: Documents/b-tags/<id>/tag.json, photo-1.jpg …, photos.vec, sightings.json
final class TagSkill: Skill, ObservableObject {
    let name = "B Tag"
    let summary = "Hold a thing in the box and say, remember my keys. Turn it slowly while I take five photos."
    let framesPerSecond = 4.0

    static let photosPerTag = 5, mostPhotos = 20
    /// The part of the frame that becomes the tag: a square in the middle, this wide. The screen draws the same box.
    nonisolated static let box = 0.7

    struct Sighting: Codable, Hashable { let view: Int; let score: Float; let region: Int; var sure: Bool; var time: Date { Date(timeIntervalSince1970: Double(view) / 1000) } }
    struct Tag: Identifiable {
        let id: UUID
        var name: String
        let created: Date
        var photos: [[Float]] = []
        var sightings: [Sighting] = []
        /// The newest time the thing was surely seen.
        var lastSeen: Date? { sightings.last { $0.sure }?.time }
        var folder: URL { TagSkill.home.appending(path: id.uuidString) }
        var picture: URL { folder.appending(path: "photo-1.jpg") }
    }
    struct Capture { let name: String; var taken = 0 }

    @Published private(set) var tags: [Tag] = []
    /// The tag being photographed now.
    @Published private(set) var capture: Capture?
    private(set) var matcher: TagMatcher?

    nonisolated private static let home = URL.documentsDirectory.appending(path: "b-tags")
    private struct Card: Codable { let name: String; let created: Date }

    private var clip: Clip?
    private var taken: [(jpeg: Data, vector: [Float])] = []
    private var best: Frame?
    private var windowStart = Date()
    private var busy = false

    func onStart(_ g: Glasses) {
        tags = Self.load()
        rebuild()
        if TagMatcher.average == nil { g.log("B Tags can't match: clip-average.bin is missing.") }
        Task {
            clip = try? await Task.detached(priority: .utility) { try Clip() }.value
            if clip == nil { g.log("B Tags can't take photos: the MobileCLIP model didn't load.") }
        }
    }

    func onSpeech(_ text: String, _ g: Glasses) {
        guard capture == nil else { return }
        if let name = Self.name(in: text) { begin(name, g) }
    }

    func onTap(_ tap: Tap, _ g: Glasses) {
        switch tap {
        case .single, .long: g.say(summary)
        case .double: g.say(tags.isEmpty ? "No B Tags yet." : "Your B Tags: \(Self.list(tags.map(\.name))).")
        }
    }

    // MARK: - Making a tag

    func begin(_ name: String, _ g: Glasses) {
        guard capture == nil else { return }
        guard clip != nil, TagMatcher.average != nil else { return g.say("One moment, I'm starting up.") }
        taken = []
        best = nil
        windowStart = Date().addingTimeInterval(1.5)  // time to hold it still
        capture = Capture(name: name)
        g.log("B Tag: photographing \"\(name)\"")
        g.say("Turn it slowly.")
    }

    func cancel(_ g: Glasses) {
        guard capture != nil else { return }
        capture = nil
        taken = []
        g.log("B Tag: cancelled")
    }

    func onFrame(_ frame: Frame, _ g: Glasses) {
        guard let capture, let clip, frame.time > windowStart else { return }
        if best == nil || frame.sharpness > best!.sharpness { best = frame }
        guard !busy, frame.time.timeIntervalSince(windowStart) >= 0.7, let keep = best else { return }
        windowStart = frame.time
        best = nil
        busy = true
        Task {
            let shot = await Task.detached(priority: .userInitiated) { () -> (Data, [Float])? in
                guard let vector = try? clip.embed(keep.pixelBuffer, square: Self.box), let jpeg = Self.crop(keep.pixelBuffer) else { return nil }
                return (jpeg, vector)
            }.value
            busy = false
            guard self.capture?.name == capture.name else { return }  // cancelled meanwhile
            guard let shot else {
                cancel(g)
                return g.say("I couldn't take the photos. Try again.")
            }
            taken.append((shot.0, shot.1))
            self.capture?.taken = taken.count
            if taken.count == Self.photosPerTag { finish(capture.name, g) }
        }
    }

    private func finish(_ name: String, _ g: Glasses) {
        let shots = taken
        capture = nil
        taken = []
        let known = tags.firstIndex { Self.same($0.name, name) }
        var tag = known.map { tags[$0] } ?? Tag(id: UUID(), name: name, created: Date())
        guard tag.photos.count + shots.count <= Self.mostPhotos else { return g.say("Your \(tag.name) already has enough photos.") }
        do {
            try FileManager.default.createDirectory(at: tag.folder, withIntermediateDirectories: true)
            for (i, shot) in shots.enumerated() {
                try shot.jpeg.write(to: tag.folder.appending(path: "photo-\(tag.photos.count + i + 1).jpg"), options: .completeFileProtection)
            }
            tag.photos += shots.map(\.vector)
            try tag.photos.flatMap { $0 }.withUnsafeBytes { Data($0) }.write(to: tag.folder.appending(path: "photos.vec"), options: [.atomic, .completeFileProtection])
            try write(tag)
        } catch {
            g.log("B Tag not saved: \(error.localizedDescription)")
            return g.say("I couldn't save that. The phone may be full.")
        }
        if let known { tags[known] = tag } else { tags.insert(tag, at: 0) }
        rebuild()
        g.log("B Tag: \"\(tag.name)\" has \(tag.photos.count) photos")
        g.say(known == nil ? "Got it. I'll look out for your \(tag.name)." : "Got it. I know your \(tag.name) better now.")
    }

    func rename(_ tag: Tag, to name: String, _ g: Glasses) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !name.isEmpty, let i = tags.firstIndex(where: { $0.id == tag.id }) else { return }
        tags[i].name = name
        do { try write(tags[i]) } catch { g.log("B Tag not renamed: \(error.localizedDescription)") }
    }

    func delete(_ tag: Tag, _ g: Glasses) {
        do { try FileManager.default.removeItem(at: tag.folder) } catch { return g.log("B Tag not deleted: \(error.localizedDescription)") }
        tags.removeAll { $0.id == tag.id }
        rebuild()
        g.log("B Tag: deleted \"\(tag.name)\"")
    }

    // MARK: - Seeing a tag

    func tag(named thing: String) -> Tag? { tags.first { Self.same($0.name, thing) } }
    func name(_ id: UUID) -> String? { tags.first { $0.id == id }?.name }

    /// The last sure view of each tag that isn't in `hits`. A newer photo of the same place without the thing must not replace it.
    func lastSightings(except hits: [TagMatcher.Hit]) -> Set<Int> {
        Set(tags.filter { tag in !hits.contains { $0.tag == tag.id } }.compactMap { $0.sightings.last { $0.sure }?.view })
    }

    /// Remembers that these tags were in the stored view.
    func saw(_ hits: [TagMatcher.Hit], view: Int, _ g: Glasses) {
        for hit in hits {
            guard let i = tags.firstIndex(where: { $0.id == hit.tag }) else { continue }
            tags[i].sightings = (tags[i].sightings + [Sighting(view: view, score: hit.score, region: hit.region, sure: hit.sure)]).suffix(300)
            writeSightings(tags[i], g)
        }
        if !hits.isEmpty {
            g.log("B Tag: " + hits.map { String(format: "%@ %.2f%@", name($0.tag) ?? "?", $0.score, $0.sure ? "" : "?") }.joined(separator: ", "))
        }
    }

    func confirm(_ tag: UUID, view: Int, _ g: Glasses) {
        guard let i = tags.firstIndex(where: { $0.id == tag }), let j = tags[i].sightings.firstIndex(where: { $0.view == view }) else { return }
        tags[i].sightings[j].sure = true
        writeSightings(tags[i], g)
    }

    /// After "forget everything": the tags stay, but there is nothing left to show.
    func forgetSightings(_ g: Glasses) {
        for i in tags.indices {
            tags[i].sightings = []
            writeSightings(tags[i], g)
        }
    }

    // MARK: - Files

    private func rebuild() {
        matcher = TagMatcher.average.flatMap { average in tags.isEmpty ? nil : TagMatcher(average: average, tags: tags.map { ($0.id, $0.photos) }) }
    }

    private func write(_ tag: Tag) throws {
        try JSONEncoder().encode(Card(name: tag.name, created: tag.created)).write(to: tag.folder.appending(path: "tag.json"), options: [.atomic, .completeFileProtection])
    }

    private func writeSightings(_ tag: Tag, _ g: Glasses) {
        do {
            try JSONEncoder().encode(tag.sightings).write(to: tag.folder.appending(path: "sightings.json"), options: [.atomic, .completeFileProtection])
        } catch { g.log("B Tag sighting not saved: \(error.localizedDescription)") }
    }

    private static func load() -> [Tag] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder -> Tag? in
            guard let id = UUID(uuidString: folder.lastPathComponent), let data = try? Data(contentsOf: folder.appending(path: "tag.json")),
                  let card = try? JSONDecoder().decode(Card.self, from: data), let numbers = try? Data(contentsOf: folder.appending(path: "photos.vec")),
                  !numbers.isEmpty, numbers.count % (Clip.size * MemoryLayout<Float>.size) == 0 else { return nil }
            let all = numbers.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            var tag = Tag(id: id, name: card.name, created: card.created)
            tag.photos = stride(from: 0, to: all.count, by: Clip.size).map { Array(all[$0..<($0 + Clip.size)]) }
            tag.sightings = (try? JSONDecoder().decode([Sighting].self, from: Data(contentsOf: folder.appending(path: "sightings.json")))) ?? []
            return tag
        }
        .sorted { $0.created > $1.created }
    }

    nonisolated private static func crop(_ buffer: CVPixelBuffer) -> Data? {
        let frame = CIImage(cvPixelBuffer: buffer), side = frame.extent.width * box
        let square = frame.cropped(to: CGRect(x: frame.extent.midX - side / 2, y: frame.extent.midY - side / 2, width: side, height: side))
        return Frame.context.jpegRepresentation(of: square, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.8])
    }

    // MARK: - Words

    /// "Remember my keys" or "this is my sunscreen" -> "keys", "sunscreen". Nil for anything else.
    static func name(in text: String) -> String? {
        var words = text.lowercased().replacingOccurrences(of: "’", with: "'").split { !($0.isLetter || $0.isNumber || $0 == "'") }.map(String.init)
        while let first = words.first, ["please", "hey", "ok", "okay", "can", "you", "and"].contains(first) { words.removeFirst() }
        if words.first == "remember" || words.first == "tag" { words.removeFirst() }
        else if words.starts(with: ["this", "is", "my"]) || words.starts(with: ["these", "are", "my"]) { words.removeFirst(3) }
        else { return nil }
        while let first = words.first, ["my", "the", "a", "an", "this", "these", "is", "are", "as", "that"].contains(first) { words.removeFirst() }
        let notNames: Set<String> = ["where", "when", "to", "me", "i", "it", "what", "how", "on", "in"]
        return words.isEmpty || words.count > 3 || words.contains(where: notNames.contains) ? nil : words.joined(separator: " ")
    }

    /// "Sun screen" is "sunscreen" and "key" is "keys".
    static func same(_ a: String, _ b: String) -> Bool {
        func plain(_ s: String) -> String {
            let letters = s.lowercased().filter { $0.isLetter || $0.isNumber }
            return letters.count > 3 && letters.hasSuffix("s") && !letters.hasSuffix("ss") ? String(letters.dropLast()) : letters
        }
        return plain(a) == plain(b)
    }

    /// "keys, tablet and sunscreen"
    static func list(_ names: [String]) -> String {
        names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }
}
