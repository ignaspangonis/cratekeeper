import CratekeeperCore
import Foundation

final class Fixture {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("cratekeeper-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func url(_ path: String) -> URL { root.appendingPathComponent(path) }

    @discardableResult
    func write(_ path: String, bytes: Data, date: Date? = nil) throws -> URL {
        let target = url(path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: target)
        if let date {
            try FileManager.default.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: target.path)
        }
        return target
    }

    @discardableResult
    func write(_ path: String, seed: UInt8, size: Int = 4096, date: Date? = nil) throws -> URL {
        try write(path, bytes: Self.bytes(seed: seed, size: size), date: date)
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: url(path).path) }

    static func bytes(seed: UInt8, size: Int) -> Data {
        Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ Int(seed) &* 7) ^ seed })
    }

    static func date(_ year: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(timeZone: .gmt, year: year, month: 6, day: 1))!
    }
}

func card(_ path: String, size: Int64, year: Int, plays: Int = 0, inRekordbox: Bool = false, copies: [String] = []) -> TrackCard {
    let date = Fixture.date(year)
    let files = ([path] + copies).map { AudioFile(path: $0, size: size, created: date, modified: date) }
    return TrackCard(group: CopyGroup(files: files), oldest: date, inRekordbox: inRekordbox || plays > 0, plays: plays)
}
