import Darwin
import Foundation

public struct FileOpError: Error, LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
}

public enum FileOps {
    public struct Dates: Equatable {
        public var created: Date?
        public var modified: Date?
    }

    public static func dates(of url: URL) -> Dates {
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return Dates(created: values?.creationDate, modified: values?.contentModificationDate)
    }

    public static func setDates(_ dates: Dates, on url: URL) throws {
        var values = URLResourceValues()
        if let created = dates.created { values.creationDate = created }
        if let modified = dates.modified { values.contentModificationDate = modified }
        var target = url
        try target.setResourceValues(values)
    }

    public static func moveToTrash(_ url: URL) throws -> URL {
        var resulting: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
        guard let trashed = resulting as URL? else { throw FileOpError(message: "Trash gave no location for \(url.lastPathComponent)") }
        return trashed
    }

    public static func restore(from trashed: URL, to original: URL, dates: Dates) throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: trashed.path) else { throw FileOpError(message: "already gone") }
        guard !manager.fileExists(atPath: original.path) else { throw FileOpError(message: "a file already sits at \(original.lastPathComponent)") }
        try manager.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        try manager.moveItem(at: trashed, to: original)
        try? setDates(dates, on: original)
    }

    public static func clone(_ source: URL, to destination: URL) throws {
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw FileOpError(message: "\(destination.lastPathComponent) already exists in \(destination.deletingLastPathComponent().lastPathComponent)")
        }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard copyfile(source.path, destination.path, nil, copyfile_flags_t(COPYFILE_CLONE_FORCE)) == 0 else {
            throw FileOpError(message: "Could not clone \(source.lastPathComponent): \(String(cString: strerror(errno))). Clones need both folders on the same APFS volume.")
        }
    }

    public static func replaceWithClone(of keeper: URL, replacing target: URL) throws {
        guard CopyGrouper.identicalBytes(keeper, target) else {
            throw FileOpError(message: "\(target.lastPathComponent) is not a byte-for-byte copy; nothing changed")
        }
        let dates = dates(of: target)
        let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
        let temporary = target.deletingLastPathComponent().appendingPathComponent(".cratekeeper-\(UUID().uuidString).tmp")
        guard copyfile(keeper.path, temporary.path, nil, copyfile_flags_t(COPYFILE_CLONE_FORCE)) == 0 else {
            throw FileOpError(message: "Could not clone \(keeper.lastPathComponent): \(String(cString: strerror(errno)))")
        }
        do {
            try copyExtendedAttributes(from: target, to: temporary)
            if let permissions = attributes[.posixPermissions] {
                try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: temporary.path)
            }
            try setDates(dates, on: temporary)
            guard rename(temporary.path, target.path) == 0 else {
                throw FileOpError(message: "Could not replace \(target.lastPathComponent): \(String(cString: strerror(errno)))")
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    public static func extendedAttributes(of url: URL) -> [String: Data] {
        let length = listxattr(url.path, nil, 0, XATTR_NOFOLLOW)
        guard length > 0 else { return [:] }
        var buffer = [CChar](repeating: 0, count: length)
        guard listxattr(url.path, &buffer, length, XATTR_NOFOLLOW) == length else { return [:] }
        let names = buffer.split(separator: 0).map { String(cString: Array($0) + [0]) }
        var result: [String: Data] = [:]
        for name in names {
            let size = getxattr(url.path, name, nil, 0, 0, XATTR_NOFOLLOW)
            guard size >= 0 else { continue }
            var data = Data(count: size)
            let read = data.withUnsafeMutableBytes { getxattr(url.path, name, $0.baseAddress, size, 0, XATTR_NOFOLLOW) }
            if read == size { result[name] = data }
        }
        return result
    }

    static func copyExtendedAttributes(from source: URL, to destination: URL) throws {
        for name in extendedAttributes(of: destination).keys {
            removexattr(destination.path, name, XATTR_NOFOLLOW)
        }
        for (name, data) in extendedAttributes(of: source) {
            let status = data.withUnsafeBytes { setxattr(destination.path, name, $0.baseAddress, data.count, 0, XATTR_NOFOLLOW) }
            guard status == 0 else { throw FileOpError(message: "Could not copy \(name) onto \(destination.lastPathComponent)") }
        }
    }
}
