import AppKit
import CratekeeperCore
import Foundation
import Observation

enum SidebarItem: String, CaseIterable, Identifiable {
    case deck, duplicates, history, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .deck: return "Deck"
        case .duplicates: return "Duplicates"
        case .history: return "History"
        case .settings: return "Settings"
        }
    }
    var icon: String {
        switch self {
        case .deck: return "rectangle.stack"
        case .duplicates: return "square.on.square"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    var selection: SidebarItem = .deck
    var showLegend = false
    var showFolderSearch = false

    let feedback: Feedback
    let library: LibraryModel
    let tags: TagModel
    let deck: DeckModel
    let duplicates: DuplicatesModel
    let settings: SettingsModel

    init(defaults: UserDefaults = .standard, arguments: [String] = ProcessInfo.processInfo.arguments) {
        feedback = Feedback()
        library = LibraryModel(feedback: feedback, defaults: defaults)
        tags = TagModel(library: library)
        deck = DeckModel(library: library, tags: tags)
        duplicates = DuplicatesModel(library: library)
        settings = SettingsModel(library: library)

        if arguments.contains("--read-only") { library.readOnly = true }
        if let index = arguments.firstIndex(of: "--root"), index + 1 < arguments.count {
            open(URL(fileURLWithPath: (arguments[index + 1] as NSString).expandingTildeInPath))
        } else if let last = library.lastRoot {
            open(last)
        }
    }

    var blocksDeckKeys: Bool {
        selection != .deck || feedback.confirmation != nil || showFolderSearch || showLegend
    }

    func open(_ url: URL) {
        deck.player.stop()
        guard library.open(url) else { return }
        tags.reset()
        settings.refresh()
    }

    func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Use as library"
        panel.message = "Pick the folder that holds your music."
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func setReadOnly(_ value: Bool) {
        library.readOnly = value
        library.defaults.set(value, forKey: Preferences.readOnly)
        if let root = library.root { open(root) }
    }
}
