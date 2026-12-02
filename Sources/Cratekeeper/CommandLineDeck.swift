import CratekeeperCore
import Foundation

enum CommandLineDeck {
    static func run(_ arguments: [String]) {
        var root: URL?
        var archives: [String] = []
        var limit = 50
        var xml: URL?
        var iterator = arguments.makeIterator()
        while let argument = iterator.next() {
            switch argument {
            case "--print-deck": root = iterator.next().map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            case "--archive": iterator.next().map { archives.append($0) }
            case "--limit": limit = iterator.next().flatMap(Int.init) ?? limit
            case "--rekordbox-xml": xml = iterator.next().map { URL(fileURLWithPath: $0) }
            default: break
            }
        }
        guard let root else {
            print("usage: Cratekeeper --print-deck <root> [--archive <folder>]... [--limit N] [--rekordbox-xml <file>]")
            return
        }
        let rekordbox = RekordboxReader.load(xml: xml)
        let snapshot = LibrarySnapshot.load(root: root, options: ScanOptions(archiveFolders: archives), rekordbox: rekordbox, progress: {
            FileHandle.standardError.write(Data(($0 + "\n").utf8))
        })
        let deck = Deck.build(cards: snapshot.cards, mode: .combined)
        print("\(snapshot.fileCount) files · \(snapshot.cards.count) cards · \(rekordbox.sourceDescription)")
        for folder in deck.folderCards {
            print("folder card: \(folder.path) · \(folder.tracks.count) tracks · \(ByteCountFormatter.string(fromByteCount: folder.totalSize, countStyle: .decimal)) · \(folder.topHits) in top 10%")
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        var rank = 0
        for item in deck.items {
            guard case .track(let card) = item else { continue }
            rank += 1
            if rank > limit { break }
            let paths = card.files.map(\.path).joined(separator: " | ")
            print(String(format: "%2d %5.0f MB %@ rb=%@ %@", rank, Double(card.totalSize) / 1e6, formatter.string(from: card.oldest), card.inRekordbox ? "y" : "n", paths))
        }
    }
}
