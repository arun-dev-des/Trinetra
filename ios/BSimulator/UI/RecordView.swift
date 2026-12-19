import SwiftUI

/// Record photos and spoken notes, and look back at earlier recordings.
struct RecordView: View {
    @EnvironmentObject var glasses: Glasses
    @ObservedObject var recorder: RecorderSkill
    @ObservedObject var finder: FindThingsSkill
    @ObservedObject var tagger: TagSkill
    @AppStorage(RecorderSkill.tagsOnlyKey) private var tagsOnly = true
    @State private var toDelete: Recording?

    var body: some View {
        NavigationStack {
            List {
                camera
                if let session = recorder.session {
                    if !tagger.tags.isEmpty { lookout(session) }
                    notes(session)
                } else {
                    choice
                    library
                }
            }
            .contentMargins(.top, 8, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if recorder.session == nil {
                    SpeakBar(hint: "Listening. Say “Start recording”.")
                } else {
                    SpeakBar(hint: "Listening. Say “Keys on the table”.", placeholder: "Or type a note") { recorder.addNote($0, glasses) }
                }
            }
            .navigationTitle("Record")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Recording.self) { RecordingView(recording: $0, recorder: recorder) }
            .confirmationDialog("Delete this recording?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                                titleVisibility: .visible, presenting: toDelete) { recording in
                Button("Delete", role: .destructive) { recorder.delete(recording, glasses) }
            } message: { Text("\(Recording.count($0.photos.count, "photo")) and \(Recording.count($0.notes.count, "note")). This can't be undone. Ask can still find what it saw, for up to 7 days.") }
        }
    }

    private var camera: some View {
        Section {
            CameraCard(tab: .record)
                .aspectRatio(1, contentMode: .fit)
                .overlay { if recorder.session != nil { RoundedRectangle(cornerRadius: 20).strokeBorder(.red, lineWidth: 4) } }
                .overlay(alignment: .top) {
                    if let session = recorder.session {
                        TimelineView(.periodic(from: session.started, by: 1)) { now in
                            let seconds = max(0, now.date.timeIntervalSince(session.started)), left = max(0, RecorderSkill.maxSeconds - seconds)
                            Pill(text: "\(Recording.length(seconds)) · " + (session.tagsOnly ? "kept \(session.photos) of \(session.checked)" : Recording.count(session.photos, "photo")) + (left < 60 ? " · \(Int(left)) s left" : ""),
                                 icon: "record.circle.fill", color: left < 60 ? .orange : .white, iconColor: .red)
                        }
                        .padding(12)
                    } else {
                        Pill(text: finder.memoryLoading ? "Starting up…" : "Not recording. Nothing is saved.", icon: "video").padding(12)
                    }
                }
                .overlay(alignment: .bottom) { shutter.padding(16) }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    private var shutter: some View {
        let on = recorder.session != nil
        return Button { on ? recorder.stop(glasses) : recorder.start(glasses) } label: {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 4).frame(width: 76, height: 76)
                RoundedRectangle(cornerRadius: on ? 6 : 31).fill(.red).frame(width: on ? 32 : 62, height: on ? 32 : 62)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(finder.memoryLoading)
        .opacity(finder.memoryLoading ? 0.4 : 1)
        .animation(.snappy, value: on)
        .sensoryFeedback(.impact, trigger: on)
        .accessibilityLabel(on ? "Stop recording" : "Start recording")
    }

    private var choice: some View {
        Section {
            if tagger.tags.isEmpty {
                Button { glasses.tab = .tag } label: { Label("Add a B Tag", systemImage: "tag") }
            } else {
                Toggle("Only save my B Tags", isOn: $tagsOnly)
            }
        } footer: {
            Text(tagger.tags.isEmpty ? "Tag the things that matter, and recordings can save only photos with them."
                 : tagsOnly ? "Looks for your \(TagSkill.list(tagger.tags.map(\.name))). Other photos aren't saved, so Ask can't find other things."
                 : "Saves a photo every second, so Ask can find anything in them.")
        }
    }

    private func lookout(_ session: RecorderSkill.Session) -> some View {
        Section("Looking for") {
            ForEach(tagger.tags) { tag in
                let seen = session.seen.contains(tag.id), maybe = session.maybe[tag.id] != nil
                HStack {
                    Text(tag.name.prefix(1).uppercased() + tag.name.dropFirst())
                    Spacer()
                    Label(seen ? "Seen" : maybe ? "Maybe" : "Not yet", systemImage: seen ? "checkmark.circle.fill" : maybe ? "questionmark.circle" : "circle")
                        .foregroundStyle(seen ? .green : .secondary)
                }
            }
        }
        .sensoryFeedback(.success, trigger: session.seen.count) { $1 > $0 }
    }

    private func notes(_ session: RecorderSkill.Session) -> some View {
        Section {
            ForEach(session.notes.reversed()) { note in NoteRow(note: note) }
                .onDelete { rows in
                    let shown = Array(session.notes.reversed())
                    rows.map { shown[$0].id }.forEach { recorder.deleteNote($0, glasses) }
                }
        } header: { Text("Notes") } footer: {
            Text(session.notes.isEmpty ? "Say where you put each thing. Every sentence becomes a note." : "Swipe left on a note to delete it.")
        }
    }

    private var library: some View {
        Section {
            ForEach(recorder.recordings) { recording in
                NavigationLink(value: recording) {
                    HStack(spacing: 12) {
                        FilePhoto(url: recording.photos.first.map(recording.url), pixels: 200, fill: true)
                            .frame(width: 48, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(recording.date.formatted(.dateTime.weekday().day().month().hour().minute())).font(.headline)
                            Text("\(Recording.length(recording.seconds)) · \(Recording.count(recording.photos.count, "photo")) · \(Recording.count(recording.notes.count, "note"))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .swipeActions(allowsFullSwipe: false) { Button("Delete") { toDelete = recording }.tint(.red) }
            }
        } header: { Text("Recordings") } footer: {
            Text(recorder.recordings.isEmpty ? "Nothing recorded yet. Tap the red button to start, for up to ten minutes. Then ask where things are." : "Kept on this phone until you delete them. Ask remembers what they showed for 7 days.")
        }
    }
}

private struct NoteRow: View {
    let note: Recording.Note

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(Recording.length(Double(note.seconds))).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            Text(note.text).foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
    }
}

/// Look back at one recording: drag through the photos, play them, or jump to a note.
struct RecordingView: View {
    @EnvironmentObject var glasses: Glasses
    @Environment(\.dismiss) private var dismiss
    let recording: Recording
    let recorder: RecorderSkill
    @State private var position = 0.0
    @State private var playing = false
    @State private var confirmDelete = false

    private var index: Int { min(Int(position), recording.photos.count - 1) }

    var body: some View {
        List {
            if recording.photos.isEmpty {
                Text("This recording has no photos.").foregroundStyle(.secondary)
            } else {
                Section {
                    VStack(spacing: 12) {
                        FilePhoto(url: recording.url(recording.photos[index]), pixels: 1200)
                            .aspectRatio(9 / 16, contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: 440)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        HStack(spacing: 12) {
                            Button { play() } label: { Image(systemName: playing ? "pause.fill" : "play.fill").frame(width: 44, height: 44) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(playing ? "Pause" : "Play")
                            if recording.photos.count > 1 {
                                Slider(value: $position, in: 0...Double(recording.photos.count - 1), step: 1) { editing in if editing { playing = false } }
                                    .accessibilityLabel("Position")
                            }
                            Text(Recording.length(recording.photos[index].seconds)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !recording.notes.isEmpty {
                Section("Notes. Tap one to see that moment") {
                    ForEach(recording.notes) { note in
                        Button { jump(to: note) } label: { NoteRow(note: note).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle(recording.date.formatted(.dateTime.day().month().hour().minute()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { confirmDelete = true } label: { Image(systemName: "trash") }.accessibilityLabel("Delete recording")
        }
        .confirmationDialog("Delete this recording?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { recorder.delete(recording, glasses); dismiss() }
        } message: { Text("This can't be undone. Ask can still find what it saw, for up to 7 days.") }
        .task(id: playing) {  // four photos a second, so four times real speed
            while playing, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, playing else { return }
                if index + 1 < recording.photos.count { position = Double(index + 1) } else { playing = false }
            }
        }
        .onDisappear { playing = false }
    }

    private func play() {
        if !playing, index == recording.photos.count - 1 { position = 0 }
        playing.toggle()
    }

    private func jump(to note: Recording.Note) {
        playing = false
        let nearest = recording.photos.indices.min { abs(recording.photos[$0].seconds - Double(note.seconds)) < abs(recording.photos[$1].seconds - Double(note.seconds)) }
        position = Double(nearest ?? 0)
    }
}
