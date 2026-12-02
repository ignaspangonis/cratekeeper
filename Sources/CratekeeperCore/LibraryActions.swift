import Foundation

public final class LibraryActions {
    public static let keepMonths = 24

    public let root: URL
    public let state: StateStore
    let now: () -> Date

    public init(root: URL, state: StateStore, now: @escaping () -> Date = Date.init) {
        self.root = root.standardizedFileURL
        self.state = state
        self.now = now
    }

    func url(_ relativePath: String) -> URL { root.appendingPathComponent(relativePath) }

    public func relativePath(of url: URL) -> String? {
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(root.path + "/") else { return nil }
        return String(path.dropFirst(root.path.count + 1))
    }

    @discardableResult
    public func trash(_ paths: [String], summary: String, kind: ActionKind = .trash) throws -> ActionEntry {
        var payload = ActionPayload()
        var failures: [String] = []
        for path in paths {
            let source = url(path)
            let dates = FileOps.dates(of: source)
            do {
                let trashed = try FileOps.moveToTrash(source)
                payload.moved.append(MovedItem(original: path, trashed: trashed.path, created: dates.created, modified: dates.modified))
            } catch {
                failures.append("\(path): \(error.localizedDescription)")
            }
        }
        guard !payload.moved.isEmpty else { throw FileOpError(message: failures.joined(separator: "\n")) }
        let entry = try log(kind, summary, payload)
        if !failures.isEmpty { throw FileOpError(message: "Some files were not trashed:\n" + failures.joined(separator: "\n")) }
        return entry
    }

    @discardableResult
    public func keep(_ paths: [String], summary: String, kind: ActionKind = .keep) throws -> ActionEntry {
        let until = Calendar.current.date(byAdding: .month, value: Self.keepMonths, to: now())!
        var payload = ActionPayload()
        for path in paths {
            payload.keeps.append(state.keepState(path))
            try state.setKeep(path, until: until)
        }
        return try log(kind, summary, payload)
    }

    @discardableResult
    public func favourite(_ card: TrackCard) throws -> (entry: ActionEntry, clone: AudioFile) {
        let folder = state.favouritesFolder(for: now())
        let destination = folder + "/" + card.primary.name
        var payload = ActionPayload()
        if card.files.contains(where: { $0.path == destination }) == false {
            try FileOps.clone(url(card.primary.path), to: url(destination))
            try state.recordClone(path: destination, source: card.primary.path)
            payload.clones.append(CreatedClone(source: card.primary.path, destination: destination))
        }
        let paths = card.files.map(\.path) + (payload.clones.isEmpty ? [] : [destination])
        for path in paths {
            payload.keeps.append(state.keepState(path))
            try state.setKeep(path, until: nil)
        }
        try state.setFavourite(card.primary.path, true)
        payload.favourites = [card.primary.path]
        let entry = try log(.favourite, "Favourite \(card.primary.name) → \(folder)", payload)
        return (entry, audioFile(destination, like: card.primary))
    }

    @discardableResult
    public func send(_ card: TrackCard, toFolder folder: String) throws -> (entry: ActionEntry, clone: AudioFile) {
        let destination = folder.isEmpty ? card.primary.name : folder + "/" + card.primary.name
        try FileOps.clone(url(card.primary.path), to: url(destination))
        try state.recordClone(path: destination, source: card.primary.path)
        var payload = ActionPayload()
        payload.clones.append(CreatedClone(source: card.primary.path, destination: destination))
        let entry = try log(.sendToFolder, "Clone \(card.primary.name) → \(folder)", payload)
        return (entry, audioFile(destination, like: card.primary))
    }

    @discardableResult
    public func dedupe(keeper: String, replacing targets: [String]) throws -> ActionEntry {
        var payload = ActionPayload()
        var failures: [String] = []
        for target in targets where target != keeper {
            do {
                let size = Int64((try? url(target).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
                try FileOps.replaceWithClone(of: url(keeper), replacing: url(target))
                try state.recordClone(path: target, source: keeper)
                payload.dedupes.append(DedupeRecord(kept: keeper, replaced: target, bytes: size))
            } catch {
                failures.append("\(target): \(error.localizedDescription)")
            }
        }
        guard !payload.dedupes.isEmpty else { throw FileOpError(message: failures.joined(separator: "\n")) }
        let saved = payload.dedupes.reduce(0) { $0 + $1.bytes }
        let entry = try log(.dedupe, "Cloned \(payload.dedupes.count) cop\(payload.dedupes.count == 1 ? "y" : "ies") of \((keeper as NSString).lastPathComponent), freed \(ByteCountFormatter.string(fromByteCount: saved, countStyle: .file))", payload)
        if !failures.isEmpty { throw FileOpError(message: "Some copies were not cloned:\n" + failures.joined(separator: "\n")) }
        return entry
    }

    public func undo(_ entry: ActionEntry) throws -> String? {
        guard entry.canUndo else { return entry.kind == .dedupe ? "Clones are full files; this entry is a record only" : "Already undone" }
        var notes: [String] = []
        for item in entry.payload.moved {
            do {
                try FileOps.restore(from: URL(fileURLWithPath: item.trashed), to: url(item.original), dates: .init(created: item.created, modified: item.modified))
            } catch {
                notes.append("\((item.original as NSString).lastPathComponent): \(error.localizedDescription)")
            }
        }
        for change in entry.payload.keeps {
            try state.restoreKeep(change)
        }
        for path in entry.payload.favourites {
            try state.setFavourite(path, false)
        }
        for clone in entry.payload.clones {
            try state.removeClone(path: clone.destination)
        }
        for clone in entry.payload.clones where FileManager.default.fileExists(atPath: url(clone.destination).path) {
            do {
                _ = try FileOps.moveToTrash(url(clone.destination))
            } catch {
                notes.append("\(clone.destination): \(error.localizedDescription)")
            }
        }
        let note = notes.isEmpty ? nil : notes.joined(separator: "; ")
        try state.markUndone(entry.id, note: note)
        return note
    }

    public func lastUndoable() -> ActionEntry? {
        state.actions(limit: 200).first { $0.canUndo }
    }

    private func log(_ kind: ActionKind, _ summary: String, _ payload: ActionPayload) throws -> ActionEntry {
        let id = try state.logAction(kind, summary: summary, payload: payload, at: now())
        return state.actions(limit: 50).first { $0.id == id }!
    }

    private func audioFile(_ path: String, like source: AudioFile) -> AudioFile {
        let dates = FileOps.dates(of: url(path))
        return AudioFile(path: path, size: source.size, created: dates.created ?? source.created, modified: dates.modified ?? source.modified)
    }
}
