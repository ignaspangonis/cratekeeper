import CratekeeperCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var excludesText = ""
    @State private var pattern = ""

    var body: some View {
        Form {
            Section("Library") {
                LabeledContent("Folder") {
                    HStack {
                        Text(model.root?.path ?? "None").lineLimit(1).truncationMode(.middle)
                        Button("Change…") { model.chooseRoot() }
                    }
                }
                Toggle("Read-only preview", isOn: Binding(get: { model.readOnly }, set: { model.setReadOnly($0) }))
                Text("Read-only never changes your files and keeps app state outside the library.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Favourites") {
                TextField("Folder pattern", text: $pattern)
                    .onSubmit { model.setFavouritesPattern(pattern) }
                Text("F clones the track into this folder inside the library. {year} becomes the current year.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Pinned folders (keys 1–9)") {
                ForEach(1...9, id: \.self) { slot in
                    LabeledContent("\(slot)") {
                        HStack {
                            Text(model.pinned[slot] ?? "—").lineLimit(1).truncationMode(.head).foregroundStyle(model.pinned[slot] == nil ? .secondary : .primary)
                            Spacer()
                            Button("Choose…") {
                                if let folder = model.pickFolder(message: "Pick a folder inside your library for key \(slot).") {
                                    model.setPinned(slot, folder)
                                }
                            }
                            if model.pinned[slot] != nil {
                                Button("Clear") { model.setPinned(slot, nil) }
                            }
                        }
                    }
                }
            }
            Section("Archive folders") {
                ForEach(model.archives, id: \.self) { folder in
                    HStack {
                        Text(folder)
                        Spacer()
                        Button("Remove") { model.setArchive(folder, false) }
                    }
                }
                Button("Add archive folder…") {
                    if let folder = model.pickFolder(message: "Archive tracks stay out of the deck and never count as duplicates.") {
                        model.setArchive(folder, true)
                    }
                }
            }
            Section("Skipped names") {
                TextField("Patterns, one per line", text: $excludesText, axis: .vertical)
                    .lineLimit(3...8)
                HStack {
                    Text("Any file or folder whose name matches is skipped. * matches anything.").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Apply") { model.setExcludes(excludesText.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }) }
                }
            }
            Section("rekordbox (read-only)") {
                LabeledContent("Source", value: model.snapshot?.rekordbox.sourceDescription ?? "Loading…")
                LabeledContent("XML fallback") {
                    HStack {
                        Text(model.rekordboxXML?.lastPathComponent ?? "None")
                        Button("Choose…") { chooseXML() }
                        if model.rekordboxXML != nil {
                            Button("Clear") { model.rekordboxXML = nil; model.reload() }
                        }
                    }
                }
                Text("Cratekeeper reads a copy of rekordbox's master.db. If that fails, export the collection from rekordbox (File → Export Collection in xml format) and pick the file here.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            excludesText = model.excludes.joined(separator: "\n")
            pattern = model.favouritesPattern
        }
    }

    private func chooseXML() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.xml]
        if panel.runModal() == .OK, let url = panel.url {
            model.rekordboxXML = url
            model.reload()
        }
    }
}
