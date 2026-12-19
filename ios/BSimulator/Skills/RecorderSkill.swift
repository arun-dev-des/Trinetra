import CoreImage
import UIKit

/// Records what the camera sees: the sharpest photo of each second, plus your spoken notes.
/// Say "start recording" and "stop recording" from either tab. While the Record tab is open, anything else you say becomes a note.
///
/// Files: Documents/test-frames/<session>/frame-0001.jpg …, frames.csv (file, seconds, sharpness), notes.txt
final class RecorderSkill: Skill, ObservableObject {
    let name = "Record"
    let summary = "Say start recording, or tap. Say where you put each thing. Say stop recording when you are done."
    let framesPerSecond = 4.0

    static let maxSeconds = 600.0  // ten minutes

    struct Session {
        let folder: URL
        let started: Date
        /// Save only frames with a B Tag in them.
        var tagsOnly = false
        var photos = 0
        var checked = 0
        var notes: [Recording.Note] = []
        /// B Tags surely seen, and the best unsure sightings of the others.
        var seen: Set<UUID> = []
        var maybe: [UUID: [(view: Int, hit: TagMatcher.Hit)]] = [:]
    }

    static let tagsOnlyKey = "tags.only"
    static var tagsOnly: Bool { UserDefaults.standard.object(forKey: tagsOnlyKey) as? Bool ?? true }

    /// The recording in progress, or nil.
    @Published private(set) var session: Session?
    /// Finished recordings, newest first.
    @Published private(set) var recordings: [Recording] = []

    private var best: (frame: Frame, sharpness: Double)?
    private var windowStart = Date()
    private var files = 0
    private var busy = false
    private var starting = false
    var needsCamera: Bool { session != nil || starting }

    func onStart(_ g: Glasses) { reload() }

    func onTap(_ tap: Tap, _ g: Glasses) {
        switch tap {
        case .single: session == nil ? start(g) : stop(g)
        case .double: g.say(session.map { "\(Recording.count($0.photos, "photo")) so far." } ?? "Not recording.")
        case .long: g.say(summary)
        }
    }

    func onSpeech(_ text: String, _ g: Glasses) {
        guard session != nil else { return }  // the screen says how to start; don't answer background talk
        addNote(text, g)
        g.say("Noted.")
    }

    /// "Start recording" and "stop recording". Short forms ("stop", "I'm done") count only while the Record tab is open.
    func command(_ text: String, onTab: Bool) -> Tap? {
        let words = text.lowercased().split { !$0.isLetter && $0 != "'" }.map(String.init)
        let line = " \(words.joined(separator: " ")) ", short = onTab && words.count <= 3
        func has(_ phrases: String...) -> Bool { phrases.contains { line.contains(" \($0) ") } }
        if session == nil {
            return has("start recording", "start the recording", "begin recording", "want to record", "record this") || short && has("start", "begin", "record", "recording") ? .single : nil
        }
        return has("stop recording", "stop the recording", "end recording", "finish recording") || short && has("stop", "done", "finish") ? .single : nil
    }

    // MARK: - Recording

    func start(_ g: Glasses) {
        guard session == nil, !starting else { return }
        // Until memory has loaded, Ask would miss what is recorded.
        guard !g.finder.memoryLoading else { return g.say("One moment, I'm starting up.") }
        starting = true
        g.updateCamera()
        g.camera.setRunning(true) { running in
            self.starting = false
            if running { self.begin(g) } else { g.say("The camera isn't on, so I can't record.") }
            g.updateCamera()
        }
    }

    private func begin(_ g: Glasses) {
        let url = Recording.home.appending(path: Recording.stamp.string(from: Date()))
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Data("file,seconds,sharpness\n".utf8).write(to: url.appending(path: "frames.csv"))
        } catch {
            g.log("Recording didn't start: \(error.localizedDescription)")
            return g.say("I couldn't start recording. The phone may be full.")
        }
        session = Session(folder: url, started: Date(), tagsOnly: Self.tagsOnly && g.tagger.matcher != nil && g.finder.memoryReady)
        windowStart = Date()
        files = 0
        best = nil
        let tagsOnly = session?.tagsOnly == true
        g.log("Recording to \(url.lastPathComponent)\(tagsOnly ? ", B Tags only" : "")")
        g.say(tagsOnly ? "Looking for your \(TagSkill.list(g.tagger.tags.map(\.name)))." : "Recording.")
    }

    func stop(_ g: Glasses, because reason: String = "", check: Bool = true) {
        guard let session else { return }
        self.session = nil
        best = nil
        g.updateCamera()
        g.log("Stopped: \(session.photos) frames in \(session.folder.lastPathComponent)")
        var words = "\(reason)Saved \(Recording.count(session.photos, "photo"))\(session.notes.isEmpty ? "" : " and \(Recording.count(session.notes.count, "note"))")."
        let unsure = session.maybe.filter { !session.seen.contains($0.key) }
        func names(_ choose: (UUID) -> Bool) -> String { TagSkill.list(g.tagger.tags.filter { choose($0.id) }.map(\.name)) }
        let seen = names(session.seen.contains), maybe = names { unsure[$0] != nil }, missed = names { !session.seen.contains($0) && unsure[$0] == nil }
        if !seen.isEmpty { words += " I saw your \(seen)." }
        if !maybe.isEmpty { words += " Maybe your \(maybe)." + (check ? " Let me check." : "") }
        if session.tagsOnly, !missed.isEmpty { words += " I didn't see your \(missed)." }
        g.say(words)
        if session.photos == 0, session.notes.isEmpty { try? FileManager.default.removeItem(at: session.folder) }
        reload()
        if check, !unsure.isEmpty { settle(unsure, g) }
    }

    /// Asks Moondream about the B Tags that were only maybe seen. The photos are kept either way.
    private func settle(_ unsure: [UUID: [(view: Int, hit: TagMatcher.Hit)]], _ g: Glasses) {
        Task {
            var yes: [String] = [], no: [String] = []
            for (id, sightings) in unsure {
                guard let name = g.tagger.name(id) else { continue }
                var sure = false
                for sighting in sightings.sorted(by: { $0.hit.score > $1.hit.score }).prefix(2) where !sure {
                    guard let chance = await g.finder.check(name, view: sighting.view, region: sighting.hit.region) else { continue }
                    g.log(String(format: "Moondream: %@ after recording? %.0f%%", name, chance * 100))
                    if chance >= FindThingsSkill.sure {
                        sure = true
                        g.tagger.confirm(id, view: sighting.view, g)
                    }
                }
                if sure { yes.append(name) } else { no.append(name) }
            }
            // A new recording or question matters more than this news.
            if case .searching = g.finder.phase { return }
            guard session == nil else { return }
            g.say((yes.isEmpty ? "" : "Yes, I saw your \(TagSkill.list(yes)). ") + (no.isEmpty ? "" : "I'm not sure about your \(TagSkill.list(no)), but I kept the photos."))
        }
    }

    /// Called for each frame that memory looked at while recording. Returns whether to keep it.
    func looked(_ frame: Frame, _ hits: [TagMatcher.Hit], _ g: Glasses) -> Bool {
        guard let session else { return !Self.tagsOnly || g.tagger.matcher == nil || !hits.isEmpty }  // stopped a moment ago
        self.session?.checked += 1
        for hit in hits {
            if hit.sure { self.session?.seen.insert(hit.tag) } else { self.session?.maybe[hit.tag, default: []].append((SightMemory.id(at: frame.time), hit)) }
        }
        guard session.tagsOnly else { return true }
        if !hits.isEmpty { save(frame, g) }
        return !hits.isEmpty
    }

    func onFrame(_ frame: Frame, _ g: Glasses) {
        guard let session else { return }
        guard frame.time.timeIntervalSince(session.started) < Self.maxSeconds else { return stop(g, because: "Ten minutes is the limit. ") }
        guard !session.tagsOnly else { return }  // `looked` decides
        let sharpness = frame.sharpness
        if best == nil || sharpness > best!.sharpness { best = (frame, sharpness) }
        guard !busy, frame.time.timeIntervalSince(windowStart) >= 1, let keep = best else { return }
        windowStart = frame.time
        best = nil
        save(keep.frame, g)
    }

    private func save(_ frame: Frame, _ g: Glasses) {
        guard let session else { return }
        busy = true
        files += 1
        let file = String(format: "frame-%04d.jpg", files), folder = session.folder
        let row = String(format: "%@,%.1f,%.1f\n", file, max(0, frame.time.timeIntervalSince(session.started)), frame.sharpness)
        Task {
            let problem = await Task.detached(priority: .utility) { () -> String? in
                do {
                    guard let jpeg = frame.image?.jpegData(compressionQuality: 0.85) else { return "the photo couldn't be made" }
                    try jpeg.write(to: folder.appending(path: file))
                    try Self.append(row, to: folder.appending(path: "frames.csv"))
                    return nil
                } catch { return error.localizedDescription }
            }.value
            busy = false
            if let problem {
                g.log("Photo not saved: \(problem)")
                if self.session?.folder == folder { stop(g, because: "I couldn't save a photo, so I stopped. The phone may be full. ") }
            } else if self.session?.folder == folder {
                self.session?.photos += 1
                if let photos = self.session?.photos, photos % 30 == 0 { g.log("Recorded \(photos) frames") }
            } else {
                reload()  // the last photo landed just after stopping
            }
        }
    }

    // MARK: - Notes

    func addNote(_ text: String, _ g: Glasses) {
        guard let session else { return }
        let note = Recording.Note(seconds: Int(Date().timeIntervalSince(session.started)), clock: Recording.clock.string(from: Date()), frame: session.photos, text: text)
        self.session?.notes.append(note)
        saveNotes(g)
        g.log("Note: \(text)")
    }

    func deleteNote(_ id: UUID, _ g: Glasses) {
        session?.notes.removeAll { $0.id == id }
        saveNotes(g)
    }

    private func saveNotes(_ g: Glasses) {
        guard let session else { return }
        do {
            try Data(session.notes.map(\.line).joined().utf8).write(to: session.folder.appending(path: "notes.txt"), options: .atomic)
        } catch { g.log("Notes not saved: \(error.localizedDescription)") }
    }

    // MARK: - Finished recordings

    func reload() {
        Task {
            let found = await Task.detached(priority: .userInitiated) { Recording.all() }.value
            recordings = found.filter { $0.folder.lastPathComponent != session?.folder.lastPathComponent }
        }
    }

    func delete(_ recording: Recording, _ g: Glasses) {
        do {
            try FileManager.default.removeItem(at: recording.folder)
            recordings.removeAll { $0.id == recording.id }
            g.log("Deleted recording \(recording.id)")
        } catch {
            g.log("Recording not deleted: \(error.localizedDescription)")
            reload()
        }
    }

    nonisolated private static func append(_ text: String, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }
}

/// One finished recording, read from its folder.
struct Recording: Identifiable, Hashable {
    struct Photo: Hashable { let file: String; let seconds: Double }
    struct Note: Identifiable, Hashable {
        let id = UUID()
        let seconds: Int
        let clock: String
        let frame: Int
        let text: String
        var line: String { "\(seconds)s\t\(clock)\tafter frame \(frame)\t\(text)\n" }
    }

    let folder: URL
    let date: Date
    let photos: [Photo]
    let notes: [Note]

    var id: String { folder.lastPathComponent }
    var seconds: Double { photos.last?.seconds ?? 0 }
    func url(_ photo: Photo) -> URL { folder.appending(path: photo.file) }

    static let home = URL.documentsDirectory.appending(path: "test-frames")
    static let stamp = formatter("yyyyMMdd-HHmmss")
    static let clock = formatter("HH:mm:ss")

    static func all() -> [Recording] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap(Recording.init).sorted { $0.date > $1.date }
    }

    init?(folder: URL) {
        guard let date = Self.stamp.date(from: folder.lastPathComponent),
              let table = try? String(contentsOf: folder.appending(path: "frames.csv"), encoding: .utf8) else { return nil }
        self.folder = folder
        self.date = date
        photos = table.split(separator: "\n").dropFirst().compactMap { row in
            let cells = row.split(separator: ",")
            guard cells.count >= 2, let seconds = Double(cells[1]) else { return nil }
            return Photo(file: String(cells[0]), seconds: seconds)
        }
        let lines = (try? String(contentsOf: folder.appending(path: "notes.txt"), encoding: .utf8)) ?? ""
        notes = lines.split(separator: "\n").compactMap { line in
            let cells = line.split(separator: "\t", maxSplits: 3).map(String.init)
            guard cells.count == 4, let seconds = Int(cells[0].dropLast()) else { return nil }
            return Note(seconds: seconds, clock: cells[1], frame: Int(cells[2].split(separator: " ").last ?? "") ?? 0, text: cells[3])
        }
    }

    /// "1 photo", "12 photos"
    static func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    /// 75 -> "1:15"
    static func length(_ seconds: Double) -> String { String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60) }

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }
}
