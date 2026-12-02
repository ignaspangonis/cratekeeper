import Foundation

public struct DeckState: Sendable {
    public private(set) var snapshot: LibrarySnapshot
    public private(set) var items: [DeckItem] = []
    public private(set) var folderCards: [FolderCard] = []
    public private(set) var mode: RankMode
    public private(set) var expandedFolders: Set<String> = []

    public init(snapshot: LibrarySnapshot, mode: RankMode = .combined, hidden: Set<String> = [], expandedFolders: Set<String> = []) {
        self.snapshot = snapshot
        self.mode = mode
        self.expandedFolders = expandedFolders
        rebuild(hidden: hidden)
    }

    public var cards: [TrackCard] { snapshot.cards }
    public var current: DeckItem? { items.first }

    public var currentTrack: TrackCard? {
        if case .track(let card) = current { return card }
        return nil
    }

    public mutating func rebuild(mode: RankMode? = nil, hidden: Set<String>) {
        if let mode { self.mode = mode }
        let deck = Deck.build(cards: snapshot.cards, mode: self.mode, hidden: hidden, expandedFolders: expandedFolders)
        items = deck.items
        folderCards = deck.folderCards
    }

    public mutating func drop(_ id: String) {
        items.removeAll { $0.id == id }
    }

    public mutating func skip() {
        guard !items.isEmpty else { return }
        items.append(items.removeFirst())
    }

    public mutating func removeFiles(_ paths: Set<String>, from cardID: String) {
        guard let card = snapshot.cards.first(where: { $0.id == cardID }) else { return }
        replace(card, with: card.files.filter { !paths.contains($0.path) })
    }

    public mutating func add(_ file: AudioFile, to cardID: String) {
        guard let card = snapshot.cards.first(where: { $0.id == cardID }) else { return }
        replace(card, with: card.files + [file])
    }

    public mutating func removeFolder(_ folder: String) {
        drop("folder:" + folder)
        let inside: (AudioFile) -> Bool = { $0.path.hasPrefix(folder + "/") }
        for card in snapshot.cards where card.files.contains(where: inside) {
            replace(card, with: card.files.filter { !inside($0) })
        }
    }

    public mutating func expand(_ folder: FolderCard, hidden: Set<String>) {
        expandedFolders.insert(folder.path)
        guard let index = items.firstIndex(where: { $0.id == folder.id }) else { return }
        let tracks = folder.tracks.filter { !$0.files.contains { hidden.contains($0.path) } }.map(DeckItem.track)
        items.replaceSubrange(index...index, with: tracks)
    }

    private mutating func replace(_ card: TrackCard, with files: [AudioFile]) {
        let updated = files.isEmpty ? nil : card.replacingFiles(files)
        if let index = snapshot.cards.firstIndex(where: { $0.id == card.id }) {
            if let updated { snapshot.cards[index] = updated } else { snapshot.cards.remove(at: index) }
        }
        if let index = items.firstIndex(where: { $0.id == card.id }) {
            if let updated { items[index] = .track(updated) } else { items.remove(at: index) }
        }
    }
}

extension TrackCard {
    public var paths: [String] { files.map(\.path) }

    public func replacingFiles(_ files: [AudioFile]) -> TrackCard {
        TrackCard(group: CopyGroup(files: files), oldest: oldest, inRekordbox: inRekordbox, plays: plays, score: score)
    }
}
