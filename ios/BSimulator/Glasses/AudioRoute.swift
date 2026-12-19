import AVFoundation

/// One audio session for mic + speaker. Bluetooth HFP lets a headset's mic
/// (B glasses, AirPods) be the input; without Bluetooth, the phone speaker is used.
enum AudioRoute {
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default,
                                    options: [.allowBluetoothHFP, .allowBluetoothA2DP, .defaultToSpeaker])
            try session.setActive(true)
        } catch {
            print("Audio session error: \(error)")
        }
    }

    /// e.g. "in: AirPods Pro · out: AirPods Pro"
    static var summary: String {
        let route = AVAudioSession.sharedInstance().currentRoute
        let inputs = route.inputs.map(\.portName).joined(separator: ", ")
        let outputs = route.outputs.map(\.portName).joined(separator: ", ")
        return "in: \(inputs.isEmpty ? "none" : inputs) · out: \(outputs.isEmpty ? "none" : outputs)"
    }
}
