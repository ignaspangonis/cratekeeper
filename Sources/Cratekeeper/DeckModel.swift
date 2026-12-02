import CratekeeperCore
import Foundation
import Observation

@MainActor
@Observable
final class DeckModel {
    var swipeOffset: CGFloat = 0
    let player = PreviewPlayer()

    @ObservationIgnored let library: LibraryModel
    @ObservationIgnored private let tags: TagModel
    private var feedback: Feedback { library.feedback }

    init(library: LibraryModel, tags: TagModel) {
        self.library = library
        self.tags = tags
    }

    var items: [DeckItem] { library.deck?.items ?? [] }
    var current: DeckItem? { library.deck?.current }
    var currentTrack: TrackCard? { library.deck?.currentTrack }

    var mode: RankMode {
        get { library.deck?.mode ?? .combined }
        set { if newValue != mode { library.rebuildDeck(mode: newValue) } }
    }

    func cardChanged() {
        swipeOffset = 0
        guard let card = currentTrack else {
            player.follow(nil)
            return
        }
        tags.load(card.primary)
        for item in items.dropFirst().prefix(3) {
            if case .track(let next) = item { tags.load(next.primary) }
        }
        player.follow(library.url(card.primary.path))
    }

    func skip() {
        library.deck?.skip()
    }

    static let swipeThreshold: CGFloat = 140

    func finishSwipe(_ distance: CGFloat) {
        swipeOffset = 0
        guard let item = current else { return }
        if distance <= -Self.swipeThreshold { requestTrash(item) } else if distance >= Self.swipeThreshold { keep(item) }
    }

    func requestTrash(_ item: DeckItem) {
        switch item {
        case .track(let card): requestTrash(card)
        case .folder(let folder): requestTrashFolder(folder)
        }
    }

    func keep(_ item: DeckItem) {
        switch item {
        case .track(let card): keep(card)
        case .folder(let folder): keepFolder(folder)
        }
    }

    func requestTrash(_ card: TrackCard) {
        guard library.writable() != nil else { return }
        guard let prompt = TrashPrompt.track(card) else {
            library.trash(card, paths: card.paths)
            return
        }
        library.requestTrash(card, paths: card.paths, title: prompt.title, lines: prompt.lines)
    }

    func requestTrashCopy(_ card: TrackCard, file: AudioFile) {
        let prompt = TrashPrompt.copy(file, of: card, inRekordbox: library.snapshot?.rekordboxTrack(file.path) != nil)
        library.requestTrash(card, paths: [file.path], title: prompt.title, lines: prompt.lines)
    }

    func keep(_ card: TrackCard) {
        guard let actions = library.writable() else { return }
        library.perform {
            try actions.keep(card.paths, summary: "Kept \(card.primary.name) for \(LibraryActions.keepMonths) months")
            library.deck?.drop(card.id)
            feedback.stamp(.keep)
            feedback.show("Kept \(card.primary.name) until \(Format.monthYear(months: LibraryActions.keepMonths)).")
        }
    }

    func favourite(_ card: TrackCard) {
        guard let actions = library.writable() else { return }
        library.perform {
            _ = try actions.favourite(card)
            library.deck?.drop(card.id)
            feedback.stamp(.favourite)
            feedback.show("Favourite: cloned into \(library.state?.favouritesFolder() ?? "favourites") and kept forever.")
        }
    }

    func send(_ card: TrackCard, to folder: String) {
        guard let actions = library.writable() else { return }
        library.perform {
            let result = try actions.send(card, toFolder: folder)
            library.deck?.add(result.clone, to: card.id)
            feedback.show("Cloned into \(folder).")
        }
    }

    func sendToPinned(_ slot: Int) {
        guard let card = currentTrack else { return }
        guard let folder = library.state?.pinned[slot] else {
            feedback.show("No folder pinned to \(slot). Pin folders in Settings.", error: true)
            return
        }
        send(card, to: folder)
    }

    func requestTrashFolder(_ folder: FolderCard) {
        guard library.writable() != nil else { return }
        let prompt = TrashPrompt.folder(folder)
        feedback.confirmation = Confirmation(title: prompt.title, lines: prompt.lines, actionLabel: prompt.actionLabel) { [weak self] in
            self?.trashFolder(folder)
        }
    }

    private func trashFolder(_ folder: FolderCard) {
        guard let actions = library.writable() else { return }
        library.perform {
            try actions.trash([folder.path], summary: "Trashed folder \(folder.path) (\(folder.tracks.count) tracks)", kind: .trashFolder)
            library.deck?.removeFolder(folder.path)
            feedback.stamp(.trash)
            feedback.show("Moved \(folder.path) to Trash. ⌘Z to undo.")
        }
    }

    func keepFolder(_ folder: FolderCard) {
        guard let actions = library.writable() else { return }
        library.perform {
            try actions.keep(folder.tracks.flatMap(\.paths), summary: "Kept folder \(folder.path) (\(folder.tracks.count) tracks)", kind: .keepFolder)
            library.deck?.drop(folder.id)
            feedback.stamp(.keep)
            feedback.show("Kept \(folder.path) until \(Format.monthYear(months: LibraryActions.keepMonths)).")
        }
    }

    func expandFolder(_ folder: FolderCard) {
        library.deck?.expand(folder, hidden: library.hidden)
    }
}
