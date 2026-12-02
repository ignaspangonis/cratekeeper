import SwiftUI

struct Shortcut {
    let key: String
    let label: String

    static let strip = [
        Shortcut(key: "D", label: "Trash"),
        Shortcut(key: "K", label: "Keep"),
        Shortcut(key: "F", label: "Favourite"),
        Shortcut(key: "Space", label: "Play"),
        Shortcut(key: "?", label: "Legend"),
    ]

    static let sections: [(String, [Shortcut])] = [
        ("Decide", [
            Shortcut(key: "D  or  swipe left", label: "Move every copy to the Trash (asks first for several copies or rekordbox tracks)"),
            Shortcut(key: "K  or  swipe right", label: "Keep: hide the track for 24 months"),
            Shortcut(key: "F", label: "Favourite: clone into the favourites folder and keep forever"),
            Shortcut(key: "1 – 9", label: "Clone into pinned folder 1–9 (pin folders in Settings)"),
            Shortcut(key: "/", label: "Search all folders and clone the track into one"),
            Shortcut(key: "S  or  ↓", label: "Skip: move the card to the end of the deck"),
            Shortcut(key: "Click a folder chip", label: "Move only that copy to the Trash"),
        ]),
        ("Folder cards", [
            Shortcut(key: "D", label: "Move the whole folder to the Trash"),
            Shortcut(key: "K", label: "Keep every track in the folder for 24 months"),
            Shortcut(key: "T  or  Return", label: "Go through the folder track by track"),
        ]),
        ("Listen", [
            Shortcut(key: "Space", label: "Play or pause; playback starts at 30% of the track"),
            Shortcut(key: "←  /  →", label: "Jump back or forward 15 seconds"),
        ]),
        ("Anywhere", [
            Shortcut(key: "⌘Z", label: "Undo the last action (History can undo any action)"),
            Shortcut(key: "?", label: "Show this legend"),
            Shortcut(key: "⌘R", label: "Rescan the library"),
            Shortcut(key: "⌘1–⌘4", label: "Deck, Duplicates, History, Settings"),
        ]),
    ]
}

struct LegendView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Controls").font(.title2.weight(.semibold))
            ForEach(Shortcut.sections, id: \.0) { section in
                VStack(alignment: .leading, spacing: 6) {
                    Text(section.0).font(.headline)
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 5) {
                        ForEach(section.1, id: \.key) { shortcut in
                            GridRow {
                                KeyCap(shortcut.key)
                                Text(shortcut.label)
                            }
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560)
    }
}
