import AppKit
import SwiftUI

struct CratekeeperApp: App {
    @State private var model = AppModel()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        DispatchQueue.main.async { NSApplication.shared.activate() }
    }

    var body: some Scene {
        Window("Cratekeeper", id: "main") {
            ContentView()
                .environment(model)
                .environment(model.feedback)
                .environment(model.library)
                .environment(model.tags)
                .environment(model.deck)
                .environment(model.duplicates)
                .environment(model.settings)
        }
        .commands {
            CommandGroup(replacing: .undoRedo) {
                Button("Undo Last Action") { model.library.undoLast() }
                    .keyboardShortcut("z")
                    .disabled(model.library.readOnly)
            }
            CommandGroup(after: .newItem) {
                Button("Open Library…") { model.chooseRoot() }
                    .keyboardShortcut("o")
                Button("Rescan") { model.library.reload() }
                    .keyboardShortcut("r")
            }
            CommandMenu("Go") {
                ForEach(Array(SidebarItem.allCases.enumerated()), id: \.element) { index, item in
                    Button(item.title) { model.selection = item }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                }
            }
            CommandGroup(replacing: .help) {
                Button("Controls") { model.showLegend = true }
                    .keyboardShortcut("/", modifiers: [.command, .shift])
            }
        }
    }
}
