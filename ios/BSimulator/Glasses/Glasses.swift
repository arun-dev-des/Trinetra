import AVFoundation
import Network
import SwiftUI

/// The simulated B glasses. Owns the hardware stand-ins and routes their
/// events to the active skill:
///   camera  -> phone back camera          (Camera.swift)
///   3 mics  -> active audio input route   (Ears.swift)
///   speakers-> active audio output route  (Voice.swift)
///   taps    -> headset remote buttons     (Taps.swift)
@MainActor
final class Glasses: ObservableObject {
    struct LogLine: Identifiable {
        enum Kind { case tap, heard, said, info, error }
        let id = UUID()
        let time = Date()
        let kind: Kind
        let text: String
    }

    let camera = Camera()
    /// Made once, before the camera starts. See CameraPreview.
    private(set) lazy var preview = CameraPreview.PreviewView(session: camera.session)
    private let ears = Ears()
    private let voice = Voice()
    private let taps = Taps()

    enum Tab: Hashable { case ask, tag, record }

    let finder = FindThingsSkill()
    let recorder = RecorderSkill()
    let tagger = TagSkill()
    /// The open tab decides who hears speech and taps. A recording goes on whichever tab is open.
    @Published var tab = Tab.ask { didSet {
        guard tab != oldValue else { return }
        if tab != .tag { tagger.cancel(self) }
        updateCamera()
    } }
    var skill: any Skill {
        switch tab {
        case .ask: finder
        case .tag: tagger
        case .record: recorder
        }
    }
    @Published private(set) var entries: [LogLine] = []
    @Published private(set) var heard = ""
    @Published private(set) var route = ""
    @Published private(set) var speaking = false
    private(set) var framesDelivered = 0
    @Published private(set) var online = true
    /// A picture a skill put on the debug screen (the glasses have no display).
    @Published private(set) var shownImage: UIImage?
    @Published private(set) var shownCaption = ""
    /// The last thing said to the wearer, for "repeat that".
    private(set) var lastSaid = ""
    /// Speech recognition runs on the phone (works offline) when true.
    var speechOnDevice: Bool { ears.onDevice }
    private let network = NWPathMonitor()
    @Published var micOn = true {
        didSet { micOn ? ears.start() : ears.stop() }
    }

    private var started = false

    // MARK: - Skill API

    /// Speak to the wearer. Interrupts whatever is being said.
    func say(_ text: String) {
        log(.said, text)
        lastSaid = text
        voice.say(text)
    }

    /// The newest camera frame (about 30 per second arrive; this is the last one).
    var latestFrame: Frame? { camera.latest }

    /// A full-resolution still from the camera. Nil when the camera is unavailable.
    func photo() async -> UIImage? {
        await camera.capturePhoto() ?? camera.latest?.image
    }

    func log(_ text: String) { log(.info, text) }

    /// Show a picture on the debug screen; nil clears it.
    func show(_ image: UIImage?, caption: String = "") {
        shownImage = image
        shownCaption = image == nil ? "" : caption
    }

    /// The camera is on only to aim (B Tag and Record tabs) and to record. Nothing is saved unless you tag a thing or record.
    func updateCamera() {
        let on = tab != .ask || recorder.needsCamera
        guard on != cameraOn else { return }
        cameraOn = on
        log(.info, "Camera \(on ? "on" : "off")")
        camera.setRunning(on)
    }
    private var cameraOn = false

    // MARK: - Lifecycle

    func start() async {
        guard !started else { return }
        started = true
        UIApplication.shared.isIdleTimerDisabled = true

        await Permissions.request { [weak self] in self?.log(.error, $0) }
        AudioRoute.configure()
        route = AudioRoute.summary
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.route = AudioRoute.summary
                self.log(.info, "Audio route: \(self.route)")
            }
        }

        network.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated {
                guard let self else { return }
                let online = path.status == .satisfied
                if online != self.online { self.log(.info, online ? "Back online." : "Offline. Answers now come from the phone.") }
                self.online = online
            }
        }
        network.start(queue: .main)

        _ = preview
        camera.onFrame = { [weak self] frame in self?.deliver(frame) }
        camera.start { [weak self] error in self?.log(.error, error) }
        updateCamera()
        camera.fps = max(finder.framesPerSecond, recorder.framesPerSecond)

        voice.onSpeakingChanged = { [weak self] speaking in
            self?.speaking = speaking
            self?.ears.muted = speaking  // don't transcribe our own voice
        }
        ears.onPartial = { [weak self] text in self?.heard = text }
        ears.onFinal = { [weak self] text in self?.hear(text) }
        ears.onError = { [weak self] error in self?.log(.error, error) }
        ears.hints = FindThingsSkill.hints + FindThingsSkill.common.map { "Remember my \($0)" }
        if micOn { ears.start() }

        taps.onTap = { [weak self] tap in self?.tap(tap, source: "headset") }
        taps.start()

        log(.info, "Glasses on. Route: \(route). Speech recognition: \(ears.onDevice ? "on-device" : "needs internet").")
        finder.onStart(self)
        recorder.onStart(self)
        tagger.onStart(self)
    }

    /// The camera stops when the app leaves the screen, so a recording ends there.
    func leftScreen() {
        tagger.cancel(self)
        recorder.stop(self, because: "The camera can't run in the background, so recording stopped. ", check: false)
    }

    /// Stop talking.
    func hush() { voice.stop() }

    // MARK: - Event routing (also used by the debug buttons)

    func tap(_ tap: Tap, source: String = "screen") {
        log(.tap, "\(tap.rawValue) (\(source))")
        skill.onTap(tap, self)
    }

    func hear(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        heard = ""
        guard !text.isEmpty else { return }
        log(.heard, text)
        if recorder.command(text, onTab: tab == .record) != nil {
            tab = .record
            return recorder.session == nil ? recorder.start(self) : recorder.stop(self)
        }
        let takingNotes = tab == .record && recorder.session != nil
        if !takingNotes {
            // "Remember my keys" and questions work from any tab.
            if text.lowercased().hasPrefix("remember"), TagSkill.name(in: text) != nil { tab = .tag }
            else if Commands.handle(text, self) { return }
            else if FindThingsSkill.thing(in: text) != nil { tab = .ask }
        }
        skill.onSpeech(text, self)
    }

    /// Typed on the Ask tab, where a bare "keys" is enough.
    func ask(_ text: String) {
        let lower = text.lowercased(), words = lower.split(separator: " ").count
        let isCommand = ["memory", "watching", "forget", "recording"].contains { lower.contains($0) }
        hear(words > 0 && words <= 4 && !isCommand && FindThingsSkill.thing(in: text) == nil ? "where is my \(text)" : text)
    }

    private func deliver(_ frame: Frame) {
        framesDelivered += 1
        finder.onFrame(frame, self)
        recorder.onFrame(frame, self)
        tagger.onFrame(frame, self)
    }

    private func log(_ kind: LogLine.Kind, _ text: String) {
        entries.insert(LogLine(kind: kind, text: text), at: 0)
        if entries.count > 200 { entries.removeLast() }
        let line = "[B] \(Date().formatted(date: .omitted, time: .standard)) \(kind): \(text)"
        print(line)  // shows in Xcode's console / devicectl --console
        LogFile.append(line)
    }
}

enum Permissions {
    @MainActor
    static func request(onProblem: (String) -> Void) async {
        if !(await AVCaptureDevice.requestAccess(for: .video)) {
            onProblem("Camera access is off. Settings > Privacy > Camera > B Simulator.")
        }
        if !(await AVAudioApplication.requestRecordPermission()) {
            onProblem("Microphone access is off. Settings > Privacy > Microphone > B Simulator.")
        }
        if !(await Ears.requestAuthorization()) {
            onProblem("Speech recognition is off. Settings > Privacy > Speech Recognition > B Simulator.")
        }
    }
}

/// Documents/b-log.txt on the phone: the log survives unplugging and Airplane Mode.
/// Copy it to a Mac with: xcrun devicectl device copy from --device <id>
///   --domain-type appDataContainer --domain-identifier com.arunkumar.bsimulator
///   --source Documents/b-log.txt --destination b-log.txt
enum LogFile {
    static let url = URL.documentsDirectory.appending(path: "b-log.txt")

    static func append(_ line: String) {
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}
