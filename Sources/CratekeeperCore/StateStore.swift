import Foundation

public enum ActionKind: String, Codable, Sendable {
    case trash, trashFolder, keep, keepFolder, favourite, sendToFolder, dedupe
}

public struct MovedItem: Codable, Equatable, Sendable {
    public var original: String
    public var trashed: String
    public var created: Date?
    public var modified: Date?
}

public struct KeepChange: Codable, Equatable, Sendable {
    public var path: String
    public var hadKeep: Bool
    public var previousUntil: Date?
}

public struct CreatedClone: Codable, Equatable, Sendable {
    public var source: String
    public var destination: String
}

public struct DedupeRecord: Codable, Equatable, Sendable {
    public var kept: String
    public var replaced: String
    public var bytes: Int64
}

public struct ActionPayload: Codable, Equatable, Sendable {
    public var moved: [MovedItem] = []
    public var keeps: [KeepChange] = []
    public var clones: [CreatedClone] = []
    public var dedupes: [DedupeRecord] = []
    public var favourites: [String] = []

    public init() {}
}

public struct ActionEntry: Identifiable, Equatable, Sendable {
    public let id: Int64
    public let kind: ActionKind
    public let date: Date
    public let summary: String
    public let payload: ActionPayload
    public let undoneAt: Date?
    public let undoNote: String?

    public var canUndo: Bool { undoneAt == nil && kind != .dedupe }
}

public final class StateStore {
    public static let directoryName = ".cratekeeper"
    public static let defaultFavouritesPattern = "{year} favourites"

    let db: SQLiteDatabase

    public init(database: SQLiteDatabase) throws {
        db = database
        try migrate()
    }

    public static func open(root: URL) throws -> StateStore {
        let directory = root.appendingPathComponent(directoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try StateStore(database: SQLiteDatabase(path: directory.appendingPathComponent("state.sqlite").path))
    }

    public static func openPreview(root: URL) throws -> StateStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Cratekeeper/preview", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        let name = root.standardizedFileURL.path.replacingOccurrences(of: "/", with: "_")
        return try StateStore(database: SQLiteDatabase(path: support.appendingPathComponent(name + ".sqlite").path))
    }

    private func migrate() throws {
        try db.execute("""
        PRAGMA journal_mode = WAL;
        CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE IF NOT EXISTS files(path TEXT PRIMARY KEY, first_seen REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS keeps(path TEXT PRIMARY KEY, until REAL);
        CREATE TABLE IF NOT EXISTS favourites(path TEXT PRIMARY KEY, at REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS archives(path TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS excludes(pattern TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS pinned(slot INTEGER PRIMARY KEY, path TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS tags(path TEXT PRIMARY KEY, size INTEGER, mtime REAL, artist TEXT, title TEXT, duration REAL, from_filename INTEGER);
        CREATE TABLE IF NOT EXISTS clones(path TEXT PRIMARY KEY, source TEXT NOT NULL, at REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS actions(id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, at REAL NOT NULL, summary TEXT NOT NULL, payload TEXT NOT NULL, undone_at REAL, undo_note TEXT);
        """)
        if meta("initialized") == nil {
            try db.transaction {
                for pattern in ScanOptions.defaultExcludes {
                    try db.run("INSERT OR IGNORE INTO excludes(pattern) VALUES (?)", [.text(pattern)])
                }
                try setMeta("initialized", "1")
            }
        }
    }

    public func meta(_ key: String) -> String? {
        (try? db.query("SELECT value FROM meta WHERE key = ?", [.text(key)]))?.first?["value"]?.string
    }

    public func setMeta(_ key: String, _ value: String) throws {
        try db.run("INSERT OR REPLACE INTO meta(key, value) VALUES (?, ?)", [.text(key), .text(value)])
    }

    public var favouritesPattern: String {
        get { meta("favourites_pattern") ?? StateStore.defaultFavouritesPattern }
        set { try? setMeta("favourites_pattern", newValue) }
    }

    public func favouritesFolder(for date: Date = Date()) -> String {
        favouritesPattern.replacingOccurrences(of: "{year}", with: String(Calendar.current.component(.year, from: date)))
    }

    public var scanOptions: ScanOptions {
        ScanOptions(excludePatterns: excludes, archiveFolders: archives)
    }

    public var excludes: [String] {
        ((try? db.query("SELECT pattern FROM excludes ORDER BY pattern")) ?? []).compactMap { $0["pattern"]?.string }
    }

    public func setExcludes(_ patterns: [String]) throws {
        try db.transaction {
            try db.run("DELETE FROM excludes")
            for pattern in patterns where !pattern.isEmpty {
                try db.run("INSERT OR IGNORE INTO excludes(pattern) VALUES (?)", [.text(pattern)])
            }
        }
    }

    public var archives: [String] {
        ((try? db.query("SELECT path FROM archives ORDER BY path")) ?? []).compactMap { $0["path"]?.string }
    }

    public func setArchive(_ path: String, _ archived: Bool) throws {
        if archived {
            try db.run("INSERT OR IGNORE INTO archives(path) VALUES (?)", [.text(path)])
        } else {
            try db.run("DELETE FROM archives WHERE path = ?", [.text(path)])
        }
    }

    public var pinned: [Int: String] {
        var result: [Int: String] = [:]
        for row in (try? db.query("SELECT slot, path FROM pinned")) ?? [] {
            if let slot = row["slot"]?.int, let path = row["path"]?.string { result[Int(slot)] = path }
        }
        return result
    }

    public func setPinned(slot: Int, path: String?) throws {
        if let path {
            try db.run("INSERT OR REPLACE INTO pinned(slot, path) VALUES (?, ?)", [.int(Int64(slot)), .text(path)])
        } else {
            try db.run("DELETE FROM pinned WHERE slot = ?", [.int(Int64(slot))])
        }
    }

    public func recordFirstSeen(_ paths: [String], at date: Date = Date()) throws -> [String: Date] {
        try db.transaction {
            for path in paths {
                try db.run("INSERT OR IGNORE INTO files(path, first_seen) VALUES (?, ?)", [.text(path), .double(date.timeIntervalSince1970)])
            }
        }
        var result: [String: Date] = [:]
        for row in try db.query("SELECT path, first_seen FROM files") {
            if let path = row["path"]?.string, let seen = row["first_seen"]?.double {
                result[path] = Date(timeIntervalSince1970: seen)
            }
        }
        return result
    }

    public func activeKeeps(at date: Date = Date()) -> Set<String> {
        let rows = (try? db.query("SELECT path FROM keeps WHERE until IS NULL OR until > ?", [.double(date.timeIntervalSince1970)])) ?? []
        return Set(rows.compactMap { $0["path"]?.string })
    }

    public func keepState(_ path: String) -> KeepChange {
        if let row = (try? db.query("SELECT until FROM keeps WHERE path = ?", [.text(path)]))?.first {
            return KeepChange(path: path, hadKeep: true, previousUntil: row["until"]?.double.map(Date.init(timeIntervalSince1970:)))
        }
        return KeepChange(path: path, hadKeep: false, previousUntil: nil)
    }

    public func setKeep(_ path: String, until: Date?) throws {
        try db.run("INSERT OR REPLACE INTO keeps(path, until) VALUES (?, ?)", [.text(path), until.map { .double($0.timeIntervalSince1970) } ?? .null])
    }

    public func restoreKeep(_ change: KeepChange) throws {
        if change.hadKeep {
            try setKeep(change.path, until: change.previousUntil)
        } else {
            try db.run("DELETE FROM keeps WHERE path = ?", [.text(change.path)])
        }
    }

    public var favourites: Set<String> {
        Set(((try? db.query("SELECT path FROM favourites")) ?? []).compactMap { $0["path"]?.string })
    }

    public func setFavourite(_ path: String, _ on: Bool) throws {
        if on {
            try db.run("INSERT OR REPLACE INTO favourites(path, at) VALUES (?, ?)", [.text(path), .double(Date().timeIntervalSince1970)])
        } else {
            try db.run("DELETE FROM favourites WHERE path = ?", [.text(path)])
        }
    }

    public var clonedPaths: Set<String> { Set(cloneLinks.keys) }

    public var cloneLinks: [String: String] {
        var links: [String: String] = [:]
        for row in (try? db.query("SELECT path, source FROM clones")) ?? [] {
            if let path = row["path"]?.string, let source = row["source"]?.string { links[path] = source }
        }
        return links
    }

    public func removeClone(path: String) throws {
        try db.run("DELETE FROM clones WHERE path = ?", [.text(path)])
    }

    public func recordClone(path: String, source: String) throws {
        try db.run("INSERT OR REPLACE INTO clones(path, source, at) VALUES (?, ?, ?)", [.text(path), .text(source), .double(Date().timeIntervalSince1970)])
    }

    public func cachedTags(path: String, size: Int64, modified: Date) -> TrackTags? {
        guard let row = (try? db.query("SELECT * FROM tags WHERE path = ? AND size = ? AND mtime = ?", [.text(path), .int(size), .double(modified.timeIntervalSince1970)]))?.first else { return nil }
        return TrackTags(
            artist: row["artist"]?.string ?? "",
            title: row["title"]?.string ?? "",
            duration: row["duration"]?.double ?? 0,
            fromFilename: row["from_filename"]?.int == 1
        )
    }

    public func storeTags(_ tags: TrackTags, path: String, size: Int64, modified: Date) throws {
        try db.run(
            "INSERT OR REPLACE INTO tags(path, size, mtime, artist, title, duration, from_filename) VALUES (?, ?, ?, ?, ?, ?, ?)",
            [.text(path), .int(size), .double(modified.timeIntervalSince1970), .text(tags.artist), .text(tags.title), .double(tags.duration), .int(tags.fromFilename ? 1 : 0)]
        )
    }

    @discardableResult
    public func logAction(_ kind: ActionKind, summary: String, payload: ActionPayload, at date: Date = Date()) throws -> Int64 {
        let json = String(decoding: try JSONEncoder().encode(payload), as: UTF8.self)
        return try db.run(
            "INSERT INTO actions(kind, at, summary, payload) VALUES (?, ?, ?, ?)",
            [.text(kind.rawValue), .double(date.timeIntervalSince1970), .text(summary), .text(json)]
        )
    }

    public func actions(limit: Int = 500) -> [ActionEntry] {
        let rows = (try? db.query("SELECT * FROM actions ORDER BY id DESC LIMIT ?", [.int(Int64(limit))])) ?? []
        return rows.compactMap { row in
            guard let id = row["id"]?.int,
                  let kind = row["kind"]?.string.flatMap(ActionKind.init(rawValue:)),
                  let at = row["at"]?.double,
                  let json = row["payload"]?.string,
                  let payload = try? JSONDecoder().decode(ActionPayload.self, from: Data(json.utf8)) else { return nil }
            return ActionEntry(
                id: id,
                kind: kind,
                date: Date(timeIntervalSince1970: at),
                summary: row["summary"]?.string ?? "",
                payload: payload,
                undoneAt: row["undone_at"]?.double.map(Date.init(timeIntervalSince1970:)),
                undoNote: row["undo_note"]?.string
            )
        }
    }

    public func markUndone(_ id: Int64, note: String?) throws {
        try db.run("UPDATE actions SET undone_at = ?, undo_note = ? WHERE id = ?", [.double(Date().timeIntervalSince1970), note.map { .text($0) } ?? .null, .int(id)])
    }
}
