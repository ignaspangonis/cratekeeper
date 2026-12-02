import Foundation

public struct LibrarySnapshot: Sendable {
    public let root: URL
    public var cards: [TrackCard]
    public let rekordbox: RekordboxLibrary

    public init(root: URL, cards: [TrackCard], rekordbox: RekordboxLibrary = .empty) {
        self.root = root
        self.cards = cards
        self.rekordbox = rekordbox
    }

    public func rekordboxTrack(_ relativePath: String) -> RekordboxTrack? {
        rekordbox.track(atAbsolutePath: root.appendingPathComponent(relativePath).path)
    }

    public static func load(
        root: URL,
        options: ScanOptions,
        rekordbox: RekordboxLibrary,
        firstSeen: ([String]) -> [String: Date] = { _ in [:] },
        progress: (String) -> Void = { _ in }
    ) -> LibrarySnapshot {
        let root = root.standardizedFileURL
        progress("Scanning files")
        let files = LibraryScanner.scan(root: root, options: options)
        progress("Grouping \(files.count) files into exact copies")
        let groups = CopyGrouper.group(files, root: root)
        let seen = firstSeen(files.map(\.path))
        let cards = Ranking.makeCards(groups: groups, firstSeen: seen) {
            rekordbox.track(atAbsolutePath: root.appendingPathComponent($0).path)
        }
        return LibrarySnapshot(root: root, cards: cards, rekordbox: rekordbox)
    }

    public var fileCount: Int { cards.reduce(0) { $0 + $1.files.count } }
}

public struct Deck: Sendable {
    public var items: [DeckItem]
    public var folderCards: [FolderCard]

    public static func build(
        cards: [TrackCard],
        mode: RankMode,
        hidden: Set<String> = [],
        expandedFolders: Set<String> = []
    ) -> Deck {
        let ranked = Ranking.rank(cards, mode: mode)
        let isHidden: (TrackCard) -> Bool = { card in card.files.contains { hidden.contains($0.path) } }
        let folders = mode == .combined ? FolderCards.find(in: ranked) : []
        var items: [DeckItem] = []
        var pulled = Set<String>()
        for folder in folders {
            folder.tracks.forEach { pulled.insert($0.id) }
            let visible = folder.tracks.filter { !isHidden($0) }
            if expandedFolders.contains(folder.path) {
                items.append(contentsOf: visible.map(DeckItem.track))
            } else if !visible.isEmpty {
                items.append(.folder(folder))
            }
        }
        items.append(contentsOf: ranked.filter { !pulled.contains($0.id) && !isHidden($0) }.map(DeckItem.track))
        return Deck(items: items, folderCards: folders)
    }
}
