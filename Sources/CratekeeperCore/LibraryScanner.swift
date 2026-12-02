import Foundation

public struct ScanOptions: Sendable {
    public var excludePatterns: [String]
    public var archiveFolders: [String]

    public static let defaultExcludes = ["*.musiclibrary", "Previous Libraries*", "PIONEER"]

    public init(excludePatterns: [String] = ScanOptions.defaultExcludes, archiveFolders: [String] = []) {
        self.excludePatterns = excludePatterns
        self.archiveFolders = archiveFolders
    }

    public func isExcluded(name: String) -> Bool {
        name.hasPrefix(".") || excludePatterns.contains { fnmatch($0, name, 0) == 0 }
    }

    public func isArchived(_ relativePath: String) -> Bool {
        archiveFolders.contains { relativePath == $0 || relativePath.hasPrefix($0 + "/") }
    }
}

public enum LibraryScanner {
    public static func scan(root: URL, options: ScanOptions) -> [AudioFile] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey]
        let rootPath = root.standardizedFileURL.path
        var files: [AudioFile] = []
        walk(directory: rootPath, relative: "", keys: keys, options: options) { files.append($0) }
        return files
    }

    private static func walk(directory: String, relative: String, keys: [URLResourceKey], options: ScanOptions, emit: (AudioFile) -> Void) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory) else { return }
        var subdirectories: [(String, String)] = []
        for name in names where !options.isExcluded(name: name) {
            let absolute = directory + "/" + name
            let relativePath = relative.isEmpty ? name : relative + "/" + name
            let url = URL(fileURLWithPath: absolute)
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isDirectory == true {
                if options.isArchived(relativePath) { continue }
                subdirectories.append((absolute, relativePath))
            } else if values.isRegularFile == true, audioExtensions.contains((name as NSString).pathExtension.lowercased()) {
                let file = AudioFile(
                    path: relativePath,
                    size: Int64(values.fileSize ?? 0),
                    created: values.creationDate ?? .distantFuture,
                    modified: values.contentModificationDate ?? .distantFuture
                )
                emit(file)
            }
        }
        for (absolute, relativePath) in subdirectories {
            walk(directory: absolute, relative: relativePath, keys: keys, options: options, emit: emit)
        }
    }
}
