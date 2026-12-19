import AVFoundation
import SwiftUI

/// Ask finds things, B Tag says which things matter, Record saves photos and notes.
struct RootView: View {
    @EnvironmentObject var glasses: Glasses
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $glasses.tab) {
            AskView(finder: glasses.finder, recorder: glasses.recorder)
                .tabItem { Label("Ask", systemImage: "magnifyingglass") }
                .tag(Glasses.Tab.ask)
            TagView(tagger: glasses.tagger)
                .tabItem { Label("B Tag", systemImage: "tag") }
                .tag(Glasses.Tab.tag)
            RecordView(recorder: glasses.recorder, finder: glasses.finder, tagger: glasses.tagger)
                .tabItem { Label("Record", systemImage: "record.circle") }
                .tag(Glasses.Tab.record)
        }
        .onChange(of: scenePhase) { if scenePhase == .background { glasses.leftScreen() } }
    }
}

/// Shows the one camera preview, made once and reused. Making a new preview layer
/// makes iOS rebuild the running camera session while the screen waits, for a second or more.
struct CameraPreview: UIViewRepresentable {
    let preview: PreviewView
    /// Only the open tab may take the preview.
    let active: Bool

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ host: UIView, context: Context) {
        guard active, preview.superview !== host else { return }
        preview.frame = host.bounds
        preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(preview)
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        convenience init(session: AVCaptureSession) {
            self.init(frame: .zero)
            let layer = layer as! AVCaptureVideoPreviewLayer
            layer.videoGravity = .resizeAspectFill
            layer.session = session
        }
    }
}

/// The live camera.
struct CameraCard: View {
    @EnvironmentObject var glasses: Glasses
    let tab: Glasses.Tab

    var body: some View {
        ZStack {
            Color.black
            if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                PermissionNote(text: "The camera is off for this app.")
            } else {
                CameraPreview(preview: glasses.preview, active: glasses.tab == tab)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Live camera")
    }
}

struct PermissionNote: View {
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            Text(text).foregroundStyle(.white)
            Button("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

/// A small label over the camera.
struct Pill: View {
    let text: String
    let icon: String
    var color = Color.white
    var iconColor: Color?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(iconColor ?? color).accessibilityHidden(true)
            Text(text).foregroundStyle(color)
        }
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(.black.opacity(0.6), in: Capsule())
    }
}

/// Mic switch, what is being heard, and typing as the quiet alternative.
struct SpeakBar: View {
    @EnvironmentObject var glasses: Glasses
    let hint: String
    var placeholder = ""
    var send: ((String) -> Void)?
    @State private var typed = ""

    var body: some View {
        VStack(spacing: 8) {
            if send != nil { statusLine }
            HStack(spacing: 10) {
                Button { glasses.micOn.toggle() } label: {
                    Image(systemName: glasses.micOn ? "mic.fill" : "mic.slash.fill")
                        .frame(width: 44, height: 44)
                        .background(glasses.micOn ? Color.accentColor : Color.secondary.opacity(0.25), in: Circle())
                        .foregroundStyle(glasses.micOn ? .white : .primary)
                }
                .accessibilityLabel(glasses.micOn ? "Turn mic off" : "Turn mic on")
                if send != nil {
                    TextField(placeholder, text: $typed)
                        .submitLabel(.send)
                        .onSubmit(submit)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                    if !typed.isEmpty {
                        Button(action: submit) { Image(systemName: "arrow.up.circle.fill").font(.system(size: 34)) }
                            .accessibilityLabel("Send")
                    }
                } else {
                    statusLine
                }
            }
        }
        .padding(.horizontal).padding(.vertical, 10)
        .background(.bar)
    }

    private var statusLine: some View {
        HStack(spacing: 8) {
            Text(status)
                .font(.subheadline)
                .foregroundStyle(glasses.heard.isEmpty ? .secondary : .primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if glasses.speaking { Button("Quiet") { glasses.hush() }.font(.subheadline.weight(.semibold)) }
        }
    }

    private var status: String {
        if glasses.speaking { return "Speaking…" }
        if !glasses.micOn { return "Mic is off." }
        if AVAudioApplication.shared.recordPermission == .denied { return "The mic is off for this app. Turn it on in the Settings app." }
        return glasses.heard.isEmpty ? hint : "“\(glasses.heard)”"
    }

    private func submit() {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        typed = ""
        if !text.isEmpty { send?(text) }
    }
}

/// A photo from disk, loaded small and off the main thread.
struct FilePhoto: View {
    let url: URL?
    var pixels = 300
    var fill = false
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.secondary.opacity(0.15)
            if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit) }
        }
        .task(id: url) {
            guard let url else { return image = nil }
            let pixels = pixels
            let loaded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
                                                kCGImageSourceCreateThumbnailWithTransform: true]
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
                return UIImage(cgImage: small)
            }.value
            if !Task.isCancelled { image = loaded }
        }
    }
}
