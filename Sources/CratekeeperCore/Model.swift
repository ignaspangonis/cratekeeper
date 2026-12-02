import Foundation

public let audioExtensions: Set<String> = ["mp3", "flac", "wav", "aif", "aiff", "m4a"]
public let losslessExtensions: Set<String> = ["flac", "wav", "aif", "aiff"]

public struct AudioFile: Hashable, Sendable {
    public let path: String
    public let size: Int64
    public let created: Date
    public let modified: Date

    public init(path: String, size: Int64, created: Date, modified: Date) {
        self.path = path
        self.size = size
        self.created = created
        self.modified = modified
    }

    public var oldestDate: Date { min(created, modified) }
    public var name: String { (path as NSString).lastPathComponent }
    public var folder: String { (path as NSString).deletingLastPathComponent }
    public var topFolder: String { path.split(separator: "/").count > 1 ? String(path.split(separator: "/")[0]) : "" }
    public var fileExtension: String { (path as NSString).pathExtension.lowercased() }
    public var isLossless: Bool { losslessExtensions.contains(fileExtension) }
}

public struct RekordboxTrack: Equatable, Sendable {
    public var plays: Int
    public var rating: Int

    public init(plays: Int = 0, rating: Int = 0) {
        self.plays = plays
        self.rating = rating
    }
}

public struct CopyGroup: Identifiable, Hashable, Sendable {
    public let files: [AudioFile]
    public var id: String { files[0].path }
    public var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }
    public var paths: [String] { files.map(\.path) }

    public init(files: [AudioFile]) {
        precondition(!files.isEmpty)
        self.files = files
    }
}

public struct TrackCard: Identifiable, Hashable, Sendable {
    public let group: CopyGroup
    public let oldest: Date
    public let inRekordbox: Bool
    public let plays: Int
    public var score: Double

    public init(group: CopyGroup, oldest: Date, inRekordbox: Bool, plays: Int, score: Double = 0) {
        self.group = group
        self.oldest = oldest
        self.inRekordbox = inRekordbox
        self.plays = plays
        self.score = score
    }

    public var id: String { group.id }
    public var files: [AudioFile] { group.files }
    public var totalSize: Int64 { group.totalSize }
    public var primary: AudioFile { group.files[0] }
}

public struct FolderCard: Identifiable, Hashable, Sendable {
    public let path: String
    public let tracks: [TrackCard]
    public let topHits: Int

    public init(path: String, tracks: [TrackCard], topHits: Int) {
        self.path = path
        self.tracks = tracks
        self.topHits = topHits
    }

    public var id: String { "folder:" + path }
    public var totalSize: Int64 { tracks.reduce(0) { $0 + $1.totalSize } }
    public var years: ClosedRange<Int>? {
        let years = tracks.map { Calendar.current.component(.year, from: $0.oldest) }
        guard let low = years.min(), let high = years.max() else { return nil }
        return low...high
    }
}

public enum DeckItem: Identifiable, Hashable, Sendable {
    case track(TrackCard)
    case folder(FolderCard)

    public var id: String {
        switch self {
        case .track(let card): return card.id
        case .folder(let card): return card.id
        }
    }
}

public enum RankMode: String, CaseIterable, Identifiable, Sendable {
    case combined, oldest, biggest
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .combined: return "Old + big"
        case .oldest: return "Oldest"
        case .biggest: return "Biggest"
        }
    }
}

public struct TrackTags: Equatable, Sendable {
    public var artist: String
    public var title: String
    public var duration: Double
    public var fromFilename: Bool

    public init(artist: String, title: String, duration: Double, fromFilename: Bool) {
        self.artist = artist
        self.title = title
        self.duration = duration
        self.fromFilename = fromFilename
    }
}
