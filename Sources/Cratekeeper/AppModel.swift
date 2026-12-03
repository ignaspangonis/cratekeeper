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

    static let musicFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/Music", isDirectory: true)

    init(defaults: UserDefaults = .standard, arguments: [String] = ProcessInfo.processInfo.arguments, musicFolder: URL? = AppModel.musicFolder) {
        // A --root run points at a fixture; its settings must never reach the real app.
        let defaults = arguments.contains("--root") ? UserDefaults(suiteName: "io.github.cratekeeper.dev") ?? defaults : defaults
        feedback = Feedback()
        library = LibraryModel(feedback: feedback, defaults: defaults)
        tags = TagModel(library: library)
        deck = DeckModel(library: library, tags: tags)
        duplicates = DuplicatesModel(library: library)
        settings = SettingsModel(library: library)

        if arguments.contains("--read-only") { library.readOnly = true }
        if let index = arguments.firstIndex(of: "--root"), index + 1 < arguments.count {
            open(URL(fileURLWithPath: (arguments[index + 1] as NSString).expandingTildeInPath))
        } else if let musicFolder {
            open(musicFolder)
        }
    }

    var blocksDeckKeys: Bool {
        selection != .deck || feedback.confirmation != nil || showFolderSearch || showLegend
    }

    func run(_ command: DeckCommand) -> Bool {
        if command == .showLegend {
            showLegend = true
            return true
        }
        guard let item = deck.current else { return false }
        switch command {
        case .showLegend: break
        case .trash: deck.requestTrash(item)
        case .keep: deck.keep(item)
        case .skip: deck.skip()
        case .togglePlay:
            guard let card = deck.currentTrack, let url = library.url(card.primary.path) else { return false }
            deck.player.toggle(url)
        case .seekBack: deck.player.jump(-PreviewPlayer.jumpSeconds)
        case .seekForward: deck.player.jump(PreviewPlayer.jumpSeconds)
        case .favourite:
            guard let card = deck.currentTrack else { return false }
            deck.favourite(card)
        case .cloneToFolder:
            guard deck.currentTrack != nil else { return false }
            showFolderSearch = true
        case .expandFolder:
            guard case .folder(let folder) = item else { return false }
            deck.expandFolder(folder)
        case .sendToPinned(let slot): deck.sendToPinned(slot)
        }
        return true
    }

    func open(_ url: URL) {
        deck.player.stop()
        guard library.open(url) else { return }
        tags.reset()
        settings.refresh()
    }

    func setReadOnly(_ value: Bool) {
        library.readOnly = value
        library.defaults.set(value, forKey: Preferences.readOnly)
        if let root = library.root { open(root) }
    }
}
