import AVFoundation

/// The glasses speakers: everything the wearer hears is spoken here, through the
/// active output route (B glasses, AirPods, or the phone speaker).
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    /// Called on the main thread when speech starts and when it stops.
    var onSpeakingChanged: ((Bool) -> Void)?

    private let synth = AVSpeechSynthesizer()
    private lazy var voice: AVSpeechSynthesisVoice? = {
        let code = AVSpeechSynthesisVoice.currentLanguageCode()
        let english = code.hasPrefix("en") ? code : "en-US"
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == english }
        return candidates.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: english)
    }()

    override init() {
        super.init()
        synth.delegate = self
        synth.usesApplicationAudioSession = true
    }

    func say(_ text: String) {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = Float(UserDefaults.standard.object(forKey: SettingsView.speechRate) as? Double ?? Double(AVSpeechUtteranceDefaultSpeechRate))
        synth.speak(utterance)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onSpeakingChanged?(true) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onSpeakingChanged?(synthesizer.isSpeaking) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onSpeakingChanged?(synthesizer.isSpeaking) }
    }
}
