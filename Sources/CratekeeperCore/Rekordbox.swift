import Foundation

public struct RekordboxLibrary: Sendable {
    public enum Source: Equatable, Sendable {
        case masterDB(URL)
        case xml(URL)
        case none(reason: String)
    }

    public let source: Source
    public let tracks: [String: RekordboxTrack]

    public static let empty = RekordboxLibrary(source: .none(reason: "Not loaded"), tracks: [:])

    public init(source: Source, tracks: [String: RekordboxTrack]) {
        self.source = source
        self.tracks = tracks.reduce(into: [:]) { $0[Self.normalize($1.key)] = $1.value }
    }

    public static func normalize(_ path: String) -> String {
        path.precomposedStringWithCanonicalMapping
    }

    public func track(atAbsolutePath path: String) -> RekordboxTrack? {
        tracks[Self.normalize(path)]
    }

    public var playedCount: Int { tracks.values.filter { $0.plays > 0 }.count }

    public var sourceDescription: String {
        switch source {
        case .masterDB(let url): return "rekordbox \(url.lastPathComponent) · \(tracks.count) tracks"
        case .xml(let url): return "rekordbox XML \(url.lastPathComponent) · \(tracks.count) tracks"
        case .none(let reason): return reason
        }
    }
}

public enum RekordboxReader {
    public static let masterKey = "402fd482c38817c35ffa8ffb8c7d93143b749e7d315df7a81732a1ff43608497"

    public static var defaultMasterDB: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Pioneer/rekordbox/master.db")
    }

    public static func load(masterDB: URL = defaultMasterDB, xml: URL?) -> RekordboxLibrary {
        var reasons: [String] = []
        if FileManager.default.fileExists(atPath: masterDB.path) {
            do {
                return RekordboxLibrary(source: .masterDB(masterDB), tracks: try readMasterDB(masterDB))
            } catch {
                reasons.append("master.db: \(error)")
            }
        } else {
            reasons.append("No rekordbox master.db found")
        }
        if let xml {
            do {
                return RekordboxLibrary(source: .xml(xml), tracks: try readXML(xml))
            } catch {
                reasons.append("XML: \(error)")
            }
        }
        reasons.append("Export the collection from rekordbox (File → Export Collection in xml format) and pick it in Settings.")
        return RekordboxLibrary(source: .none(reason: reasons.joined(separator: " ")), tracks: [:])
    }

    public static func readMasterDB(_ url: URL) throws -> [String: RekordboxTrack] {
        let copyDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("cratekeeper-rb-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: copyDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: copyDirectory) }
        let copy = copyDirectory.appendingPathComponent("master.db")
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: url.path + suffix)
            if FileManager.default.fileExists(atPath: source.path) {
                try FileManager.default.copyItem(at: source, to: URL(fileURLWithPath: copy.path + suffix))
            }
        }
        let db = try SQLiteDatabase(path: copy.path, key: masterKey)
        var tracks: [String: RekordboxTrack] = [:]
        var pathsByID: [String: String] = [:]
        for row in try db.query("SELECT ID, FolderPath, DJPlayCount, Rating FROM djmdContent WHERE FolderPath IS NOT NULL AND FolderPath != ''") {
            guard let path = row["FolderPath"]?.string else { continue }
            let id = row["ID"].map(idString) ?? ""
            pathsByID[id] = path
            tracks[path] = RekordboxTrack(plays: Int(row["DJPlayCount"]?.int ?? 0), rating: Int(row["Rating"]?.int ?? 0))
        }
        var history: [String: Int] = [:]
        for row in try db.query("SELECT ContentID FROM djmdSongHistory") {
            if let id = row["ContentID"].map(idString), let path = pathsByID[id] { history[path, default: 0] += 1 }
        }
        for (path, count) in history {
            if var track = tracks[path] {
                track.plays = max(track.plays, count)
                tracks[path] = track
            }
        }
        return tracks
    }

    private static func idString(_ value: SQLValue) -> String {
        switch value {
        case .text(let s): return s
        case .int(let i): return String(i)
        case .double(let d): return String(Int64(d))
        case .null: return ""
        }
    }

    public static func readXML(_ url: URL) throws -> [String: RekordboxTrack] {
        guard let parser = XMLParser(contentsOf: url) else { throw FileOpError(message: "Cannot open \(url.lastPathComponent)") }
        let delegate = CollectionParser()
        parser.delegate = delegate
        guard parser.parse() else { throw parser.parserError ?? FileOpError(message: "Cannot parse \(url.lastPathComponent)") }
        guard delegate.sawCollection else { throw FileOpError(message: "\(url.lastPathComponent) has no rekordbox COLLECTION") }
        return delegate.tracks
    }

    private final class CollectionParser: NSObject, XMLParserDelegate {
        var tracks: [String: RekordboxTrack] = [:]
        var sawCollection = false
        private var inCollection = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            if name == "COLLECTION" { inCollection = true; sawCollection = true }
            guard inCollection, name == "TRACK", let location = attributes["Location"],
                  let url = URL(string: location), url.isFileURL else { return }
            tracks[url.path] = RekordboxTrack(plays: Int(attributes["PlayCount"] ?? "") ?? 0, rating: Int(attributes["Rating"] ?? "") ?? 0)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "COLLECTION" { inCollection = false }
        }
    }
}
