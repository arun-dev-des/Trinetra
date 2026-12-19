import AVFoundation
import SwiftUI

struct SettingsView: View {
    static let speechRate = "voice.rate"

    @EnvironmentObject var glasses: Glasses
    @ObservedObject var finder: FindThingsSkill
    @Environment(\.dismiss) private var dismiss
    @State private var confirmErase = false
    @AppStorage(SettingsView.speechRate) private var rate = Double(AVSpeechUtteranceDefaultSpeechRate)

    @AppStorage(Online.switchKey) private var online = false
    private let canGoOnline = Online() != nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Online check", isOn: $online).disabled(!canGoOnline)
                } footer: {
                    Text(canGoOnline
                        ? "On: the best three photos for your question go to our AWS service, where Claude says where the thing is. Photos that look like ID or bank cards stay on this phone. Off: nothing leaves this phone."
                        : "Not set up: copy online.json to this phone first. Nothing leaves this phone.")
                }
                .onChange(of: online) { if online, let service = Online() { Task { await service.warm() } } }

                Section {
                    LabeledContent("Photos kept", value: "\(finder.stored)")
                    Button("Erase memory", role: .destructive) { confirmErase = true }
                        .disabled(finder.stored == 0)
                        .confirmationDialog("Erase everything I've seen?", isPresented: $confirmErase, titleVisibility: .visible) {
                            Button("Erase", role: .destructive) { finder.forget(glasses) }
                        } message: { Text("This can't be undone. Recordings are kept.") }
                } header: { Text("Memory") } footer: {
                    Text("What the camera sees is kept for 7 days, so you can ask about it. It keeps watching while you record.")
                }

                Section("Models on this phone") {
                    LabeledContent("MobileCLIP 2", value: "Finds the photo")
                    LabeledContent("Moondream 2", value: Moondream.isInstalled ? "Checks the photo" : "Not installed")
                }

                Section("Voice") {
                    Slider(value: $rate, in: Double(AVSpeechUtteranceMinimumSpeechRate)...Double(AVSpeechUtteranceMaximumSpeechRate)) {
                        Text("Speech rate")
                    }
                }

                Section { NavigationLink("Debug log and tap buttons") { DebugView() } }

                Section("Headset buttons") {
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
