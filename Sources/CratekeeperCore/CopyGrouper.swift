import CryptoKit
import Foundation

public enum CopyGrouper {
    static let edgeBytes = 65_536

    public static func group(_ files: [AudioFile], root: URL) -> [CopyGroup] {
        var bySize: [Int64: [AudioFile]] = [:]
        var sizeOrder: [Int64] = []
        for file in files {
            if bySize[file.size] == nil { sizeOrder.append(file.size) }
            bySize[file.size, default: []].append(file)
        }
        var groups: [CopyGroup] = []
        for size in sizeOrder {
            let sameSize = bySize[size]!
            if sameSize.count == 1 {
                groups.append(CopyGroup(files: sameSize))
                continue
            }
            var byHash: [String: [AudioFile]] = [:]
            var hashOrder: [String] = []
            for file in sameSize {
                let hash = quickHash(root.appendingPathComponent(file.path), size: size) ?? "unreadable:" + file.path
                if byHash[hash] == nil { hashOrder.append(hash) }
                byHash[hash, default: []].append(file)
            }
            groups.append(contentsOf: hashOrder.map { CopyGroup(files: byHash[$0]!) })
        }
        return groups
    }

    public static func quickHash(_ url: URL, size: Int64) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = Insecure.SHA1()
        guard let head = try? handle.read(upToCount: edgeBytes) else { return nil }
        hasher.update(data: head)
        if size > Int64(edgeBytes * 2) {
            guard (try? handle.seek(toOffset: UInt64(size) - UInt64(edgeBytes))) != nil,
                  let tail = try? handle.read(upToCount: edgeBytes) else { return nil }
            hasher.update(data: tail)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func identicalBytes(_ a: URL, _ b: URL) -> Bool {
        guard let sizeA = (try? a.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
              let sizeB = (try? b.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
              sizeA == sizeB,
              let handleA = try? FileHandle(forReadingFrom: a),
              let handleB = try? FileHandle(forReadingFrom: b) else { return false }
        defer {
            try? handleA.close()
            try? handleB.close()
        }
        while true {
            let chunkA = (try? handleA.read(upToCount: 1 << 20)) ?? nil
            let chunkB = (try? handleB.read(upToCount: 1 << 20)) ?? nil
            if chunkA != chunkB { return false }
            if chunkA == nil || chunkA!.isEmpty { return true }
        }
    }
}
