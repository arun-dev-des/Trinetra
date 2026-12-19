import AVFoundation
import Speech

/// The glasses mics: continuous speech recognition on whatever input the audio
/// route uses (B glasses, AirPods, or the phone mic). An utterance ends after
/// a short pause and is handed over as one final string.
/// Used from the main thread only; callbacks arrive on the main thread.
final class Ears {
    var onPartial: ((String) -> Void)?
    var onFinal: ((String) -> Void)?
    var onError: ((String) -> Void)?

    /// While true (we're speaking), anything heard is thrown away.
    var muted = false {
        didSet {
            guard muted != oldValue, running else { return }
            if muted {
                beginUtterance()  // drop what was half-heard
            } else {
                // Let the speaker's tail die out before listening again.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    guard let self, !self.muted, self.running else { return }
                    self.beginUtterance()
                }
            }
        }
    }

    /// True when recognition runs on the phone, so it works without internet.
    var onDevice: Bool { recognizer?.supportsOnDeviceRecognition == true }

    /// Phrases the recognizer should expect.
    var hints: [String] = []

    /// Seconds of silence that end an utterance.
    var pause: TimeInterval = 1.2

    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")) ?? SFSpeechRecognizer()
    private let box = RequestBox()
    private var task: SFSpeechRecognitionTask?
    private var generation = 0
    private var text = ""
    private var silenceTimer: Timer?
    private var running = false
    private var observer: NSObjectProtocol?

    static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    func start() {
        guard !running else { return }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized, recognizer?.isAvailable == true else {
            onError?("Speech recognition isn't available.")
            return
        }
        do {
            try startEngine()
        } catch {
            onError?("Mic didn't start: \(error.localizedDescription)")
            return
        }
        running = true
        beginUtterance()
        // Plugging in or connecting Bluetooth changes the input format: restart.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.running else { return }
            try? self.startEngine()
            self.beginUtterance()
        }
    }

    func stop() {
        running = false
        if let observer { NotificationCenter.default.removeObserver(observer) }
        silenceTimer?.invalidate()
        task?.cancel()
        box.request?.endAudio()
        box.request = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        onPartial?("")
    }

    private func startEngine() throws {
        engine.stop()
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw NSError(domain: "Ears", code: 1, userInfo: [NSLocalizedDescriptionKey: "no microphone"]) }
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: box.append)
        engine.prepare()
        try engine.start()
    }

    /// Start a fresh recognition request (each utterance gets its own).
    private func beginUtterance() {
        silenceTimer?.invalidate()
        task?.cancel()
        box.request?.endAudio()
        text = ""
        onPartial?("")

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.contextualStrings = hints
        if recognizer?.supportsOnDeviceRecognition == true { request.requiresOnDeviceRecognition = true }
        box.request = request

        generation += 1
        let current = generation
        task = recognizer?.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, current == self.generation, self.running else { return }
                if let result {
                    self.heard(result.bestTranscription.formattedString, final: result.isFinal)
                } else if error != nil {
                    // Task ended (silence limit, ~1 min cap, interruption): just listen again.
                    self.finish()
                }
            }
        }
    }

    private func heard(_ newText: String, final: Bool) {
        guard !muted else { return }
        text = newText
        onPartial?(newText)
        silenceTimer?.invalidate()
        if final { finish(); return }
        silenceTimer = Timer.scheduledTimer(withTimeInterval: pause, repeats: false) { [weak self] _ in self?.finish() }
    }

    private func finish() {
        let utterance = text
        beginUtterance()
        if !muted, !utterance.isEmpty { onFinal?(utterance) }
    }
}

/// Hands audio buffers from the audio thread to the current request.
private final class RequestBox {
    private let lock = NSLock()
    private var _request: SFSpeechAudioBufferRecognitionRequest?

    var request: SFSpeechAudioBufferRecognitionRequest? {
        get { lock.withLock { _request } }
        set { lock.withLock { _request = newValue } }
    }

    func append(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) {
        request?.append(buffer)
    }
}
