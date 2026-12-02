import CratekeeperCore
import SwiftUI

struct FolderSearchView: View {
    @Environment(DeckModel.self) private var deck
    @Environment(SettingsModel.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var folders: [String] = []
    @State private var selected = 0

    var body: some View {
        let matches = FuzzyMatch.rank(folders, query: query).prefix(40).map { $0 }
        VStack(alignment: .leading, spacing: 10) {
            Text(deck.currentTrack.map { "Clone \($0.primary.name) into…" } ?? "Clone into…").font(.headline).lineLimit(1)
            TextField("Search folders", text: $query)
                .textFieldStyle(.roundedBorder)
                .onSubmit { pick(matches) }
                .onKeyPress(.downArrow) { selected = min(selected + 1, max(matches.count - 1, 0)); return .handled }
                .onKeyPress(.upArrow) { selected = max(selected - 1, 0); return .handled }
                .onChange(of: query) { selected = 0 }
            List(Array(matches.enumerated()), id: \.element) { index, folder in
                Text(folder)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .padding(.vertical, 2)
                    .listRowBackground(index == selected ? Color.accentColor.opacity(0.25) : Color.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { selected = index; pick(matches) }
            }
            .frame(height: 320)
            HStack {
                Text("Return clones · Esc closes").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 520)
        .onAppear { folders = settings.allFolders }
    }

    private func pick(_ matches: [String]) {
        guard matches.indices.contains(selected), let card = deck.currentTrack else { return }
        deck.send(card, to: matches[selected])
        dismiss()
    }
}
