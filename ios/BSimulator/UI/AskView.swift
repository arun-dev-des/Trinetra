import AVFoundation
import SwiftUI

/// Ask where something is. The answer is spoken and shown as a photo with the spot outlined.
struct AskView: View {
    @EnvironmentObject var glasses: Glasses
    @ObservedObject var finder: FindThingsSkill
    @ObservedObject var recorder: RecorderSkill
    @State private var showSettings = false

    private static let examples = ["keys", "wallet", "medicine", "glasses", "charger", "water bottle"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let session = recorder.session { recordingNow(session) }
                    switch finder.phase {
                    case .idle: home
                    case .searching(let step): searching(step)
                    case .found, .maybe: if let answer = finder.answer { result(answer) }
                    case .missing:
                        message("I don't think I've seen \(Moondream.withArticle(finder.thing))", "I checked the closest photos and wasn't sure about any of them.",
                                icon: "questionmark.circle", action: "Show the closest photos") { finder.next(glasses) }
                    case .noMore: message("No more photos of \(finder.thing)", "Show it to the camera next time you put it down.", icon: "photo.stack")
                    case .failed(let why): message("That didn't work", why, icon: "exclamationmark.triangle")
                    }
                }
                .padding()
                .animation(.default, value: finder.phase)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .top, spacing: 0) {
                SpeakBar(hint: "Listening. Say “Where are my keys?”", placeholder: "Or type a thing") { glasses.ask($0) }
            }
            .navigationTitle("Where is it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView(finder: finder) }
            .alert("Erase everything I've seen?", isPresented: Binding(get: { finder.forgetAsked != nil }, set: { if !$0 { finder.cancelForget() } })) {
                Button("Erase", role: .destructive) { finder.forget(glasses) }
                Button("Keep", role: .cancel) {}
            } message: { Text("This can't be undone. Recordings are kept.") }
        }
    }

    // MARK: - Nothing asked yet

    private var home: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                Text(finder.recent.isEmpty ? "Try asking for" : "Ask again").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                    ForEach(finder.recent.isEmpty ? Self.examples : finder.recent, id: \.self) { thing in
                        Button { finder.find(thing, glasses) } label: {
                            Text(thing.prefix(1).uppercased() + thing.dropFirst()).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity, minHeight: 32)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                    }
                }
            }
            memoryLine
        }
    }

    /// There is no live view here, so this line says whether the camera is watching.
    @ViewBuilder private var memoryLine: some View {
        if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
            HStack {
                Label("The camera is off, so I can't remember new things.", systemImage: "video.slash.fill")
                Spacer()
                Button("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }.buttonStyle(.bordered)
            }
            .font(.subheadline)
        } else {
            HStack {
                Label { Text(watching.text).monospacedDigit() } icon: { Image(systemName: watching.icon).foregroundStyle(watching.color) }
                Spacer()
                if finder.ready {
                    Button(finder.paused ? "Resume" : "Pause") { finder.setPaused(!finder.paused, glasses) }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(finder.paused ? "Resume memory" : "Pause memory")
                }
            }
            .font(.subheadline)
            .padding(14)
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var watching: (text: String, icon: String, color: Color) {
        if finder.paused { return ("Memory paused", "pause.fill", .orange) }
        if !finder.ready { return ("Starting up…", "hourglass", .secondary) }
        switch finder.heat {
        case .critical: return ("Too hot. Not watching", "thermometer.high", .orange)
        case .serious: return ("Hot. Watching less often", "thermometer.medium", .orange)
        default: return ("Watching · \(Recording.count(finder.stored, "photo")) kept", "eye.fill", .green)
        }
    }

    // MARK: - Answers

    private func searching(_ step: String) -> some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large)
            Text("Looking for your \(finder.thing)").font(.title2.bold())
            Text(step).foregroundStyle(.secondary).monospacedDigit()
            Button("Cancel") { glasses.hush(); finder.dismiss(glasses) }.buttonStyle(.bordered).controlSize(.large)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 320)
    }

    private func result(_ answer: FindThingsSkill.Answer) -> some View {
        let sure = finder.phase == .found
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(sure ? finder.thing.prefix(1).uppercased() + finder.thing.dropFirst() : "Could this be your \(finder.thing)?").font(.title2.bold())
                if !answer.place.isEmpty { Text(answer.place).font(.title3) }
                Text("Seen \(FindThingsSkill.ago(answer.time)) · \(answer.time.formatted(.dateTime.weekday().hour().minute()))").foregroundStyle(.secondary)
            }
            if let image = answer.image {
                Image(uiImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .frame(maxWidth: .infinity, maxHeight: 380)
                    .accessibilityLabel("Photo of where \(finder.thing) was seen, outlined in yellow")
            }
            HStack(spacing: 12) {
                Button { finder.next(glasses) } label: { Text("Not there").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                Button { glasses.hush(); finder.dismiss(glasses) } label: { Text("Got it").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
        }
    }

    private func message(_ title: String, _ detail: String, icon: String, action: String? = nil, run: @escaping () -> Void = {}) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 44)).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(.title2.bold())
            Text(detail).foregroundStyle(.secondary)
            if let action { Button(action, action: run).buttonStyle(.borderedProminent).controlSize(.large) }
            Button("Ask something else") { finder.dismiss(glasses) }.buttonStyle(.bordered).controlSize(.large)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 320)
    }

    private func recordingNow(_ session: RecorderSkill.Session) -> some View {
        HStack {
            Image(systemName: "record.circle.fill").foregroundStyle(.red)
            Text("Recording \(Text(session.started, style: .timer))").monospacedDigit()
            Spacer()
            Button("Stop") { recorder.stop(glasses) }.buttonStyle(.borderedProminent).tint(.red)
        }
        .padding(12)
        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }
}
