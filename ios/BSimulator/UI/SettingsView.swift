import AVFoundation
import SwiftUI

struct SettingsView: View {
    static let speechRate = "voice.rate"

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsView.speechRate) private var rate = Double(AVSpeechUtteranceDefaultSpeechRate)

    var body: some View {
        NavigationStack {
            Form {
                Section("Models on this phone") {
                    LabeledContent("MobileCLIP 2", value: "Finds the photo")
                    LabeledContent("Moondream 2", value: Moondream.isInstalled ? "Checks the photo" : "Not installed")
                }

                Section("Voice") {
                    Slider(value: $rate, in: Double(AVSpeechUtteranceMinimumSpeechRate)...Double(AVSpeechUtteranceMaximumSpeechRate)) {
                        Text("Speech rate")
                    }
                }

                Section("Hardware mapping") {
                    LabeledContent("Camera", value: "Phone back camera")
                    LabeledContent("Mics / speakers", value: "Active audio route")
                    LabeledContent("Tap", value: "Play / pause")
                    LabeledContent("Double tap", value: "Next track")
                    LabeledContent("Long press", value: "Previous track")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
