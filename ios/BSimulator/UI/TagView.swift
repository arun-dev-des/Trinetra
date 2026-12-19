import SwiftUI

/// Show a thing and name it. Recordings then look out for it.
struct TagView: View {
    @EnvironmentObject var glasses: Glasses
    @ObservedObject var tagger: TagSkill
    @State private var toDelete: TagSkill.Tag?
    @State private var toRename: TagSkill.Tag?
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                camera
                list
            }
            .contentMargins(.top, 8, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SpeakBar(hint: "Listening. Say “Remember my keys”.", placeholder: "Or type its name") { tagger.begin(TagSkill.name(in: "remember \($0)") ?? $0.lowercased(), glasses) }
            }
            .navigationTitle("B Tag")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Delete this B Tag?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible, presenting: toDelete) { tag in
                Button("Delete \(tag.name)", role: .destructive) { tagger.delete(tag, glasses) }
            } message: { _ in Text("Recordings stop looking for it. Photos already saved are kept.") }
            .alert("Rename", isPresented: Binding(get: { toRename != nil }, set: { if !$0 { toRename = nil } }), presenting: toRename) { tag in
                TextField("Name", text: $newName)
                Button("Save") { tagger.rename(tag, to: newName, glasses) }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var camera: some View {
        Section {
            CameraCard(tab: .tag)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    GeometryReader { space in
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(tagger.capture == nil ? .white : .green, style: StrokeStyle(lineWidth: 3, dash: tagger.capture == nil ? [10, 8] : []))
                            .frame(width: space.size.width * TagSkill.box, height: space.size.width * TagSkill.box)
                            .position(x: space.size.width / 2, y: space.size.height / 2)
                    }
                    .accessibilityHidden(true)
                }
                .overlay(alignment: .top) {
                    Pill(text: tagger.capture.map { "\($0.name.prefix(1).uppercased() + $0.name.dropFirst()) · \($0.taken) of \(TagSkill.photosPerTag). Turn it slowly" } ?? "Fill the box with one thing",
                         icon: tagger.capture == nil ? "viewfinder" : "camera.fill").padding(10)
                }
                .overlay(alignment: .bottom) {
                    if tagger.capture != nil { Button("Cancel") { tagger.cancel(glasses) }.buttonStyle(.borderedProminent).tint(.black.opacity(0.6)).padding(8) }
                }
                .sensoryFeedback(.impact, trigger: tagger.capture?.taken)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    private var list: some View {
        Section {
            ForEach(tagger.tags) { tag in
                HStack(spacing: 12) {
                    FilePhoto(url: tag.picture, pixels: 200, fill: true).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tag.name.prefix(1).uppercased() + tag.name.dropFirst()).font(.headline)
                        Text(tag.lastSeen.map { "Seen \(FindThingsSkill.ago($0))" } ?? "Not seen yet").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if tag.lastSeen != nil {
                        Button("Find") { glasses.tab = .ask; glasses.finder.find(tag.name, glasses) }.buttonStyle(.bordered)
                    }
                }
                .swipeActions(allowsFullSwipe: false) {
                    Button("Delete") { toDelete = tag }.tint(.red)
                    Button("Rename") { newName = tag.name; toRename = tag }.tint(.gray)
                }
            }
        } header: { Text("Your B Tags") } footer: {
            Text(tagger.tags.isEmpty ? "Hold up something you often lose and say “Remember my keys”. Five photos are taken, and they stay on this phone."
                 : "Say the same name again to add more photos, for example in dim light or from another side. Swipe left to rename or delete.")
        }
    }
}
