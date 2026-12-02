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
        }
        .commands {
            CommandGroup(replacing: .undoRedo) {
                Button("Undo Last Action") { model.undoLast() }
                    .keyboardShortcut("z")
                    .disabled(model.readOnly)
            }
            CommandGroup(after: .newItem) {
                Button("Open Library…") { model.chooseRoot() }
                    .keyboardShortcut("o")
                Button("Rescan") { model.reload() }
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
