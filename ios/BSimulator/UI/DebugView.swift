import AVFoundation
import SwiftUI

/// Debug only: the real glasses have no display. Everything the wearer
/// gets is spoken; this screen shows what the glasses hear and say.
struct DebugView: View {
    @EnvironmentObject var glasses: Glasses
    @AppStorage(Online.switchKey) private var onlineCheck = false
    @State private var typed = ""

    var body: some View {
        List {
            if let image = glasses.shownImage {
                Section("Found") {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 420)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text(glasses.shownCaption).font(.footnote)
                }
            }

            Section("Glasses") {
                LabeledContent("Audio", value: glasses.route)
                    .font(.footnote)
                LabeledContent("Checking", value: onlineCheck ? "Claude online, then Moondream" : "Moondream, on this phone")
                LabeledContent("Network", value: glasses.online ? "Online" : "Offline")
                LabeledContent("Speech recognition", value: glasses.speechOnDevice ? "On-device" : "Needs internet")
                Toggle("Mics listening", isOn: $glasses.micOn)
                LabeledContent("Hearing", value: glasses.speaking ? "(muted while speaking)" : (glasses.heard.isEmpty ? "…" : glasses.heard))
                if glasses.skill.framesPerSecond > 0 {
                    LabeledContent("Frames to skill", value: "\(glasses.framesDelivered) at \(glasses.skill.framesPerSecond.formatted())/s")
                }
            }

            Section("Simulate temple taps") {
                HStack {
                    tapButton(.single, "Tap")
                    tapButton(.double, "Double")
                    tapButton(.long, "Long")
                }
                TextField("Say something (typed speech)", text: $typed)
                    .submitLabel(.send)
                    .onSubmit { glasses.hear(typed); typed = "" }
            }

            Section("Log") {
                ForEach(glasses.entries) { line in
                    Label {
                        Text(line.text).font(.callout)
                    } icon: {
                        Image(systemName: line.icon).foregroundStyle(line.color)
                    }
                }
            }
        }
        .navigationTitle("Debug")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tapButton(_ tap: Tap, _ title: String) -> some View {
        Button(title) { glasses.tap(tap) }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
    }
}

private extension Glasses.LogLine {
    var icon: String {
        switch kind {
        case .tap: "hand.tap"
        case .heard: "mic"
        case .said: "speaker.wave.2"
        case .info: "info.circle"
        case .error: "exclamationmark.triangle"
        }
    }

    var color: Color {
        switch kind {
        case .tap: .orange
        case .heard: .blue
        case .said: .green
        case .info: .secondary
        case .error: .red
        }
    }
}
