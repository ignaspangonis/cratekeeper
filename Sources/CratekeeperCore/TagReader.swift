import AVFoundation
import Foundation

public enum TagReader {
    public static func read(_ url: URL) async -> TrackTags {
        let asset = AVURLAsset(url: url)
        let duration = (try? await asset.load(.duration).seconds).flatMap { $0.isFinite ? $0 : nil } ?? 0
        var artist: String?
        var title: String?
        if let formats = try? await asset.load(.availableMetadataFormats) {
            for format in formats {
                guard let items = try? await asset.loadMetadata(for: format) else { continue }
                for item in items {
                    let key = item.commonKey ?? identifierKey(item.identifier)
                    guard key == .commonKeyArtist || key == .commonKeyTitle,
                          let value = try? await item.load(.stringValue)?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !value.isEmpty else { continue }
                    if key == .commonKeyArtist, artist == nil { artist = value }
                    if key == .commonKeyTitle, title == nil { title = value }
                }
            }
        }
        if let artist, let title {
            return TrackTags(artist: artist, title: title, duration: duration, fromFilename: false)
        }
        let parsed = parseFilename(url.lastPathComponent)
        return TrackTags(artist: artist ?? parsed.artist, title: title ?? parsed.title, duration: duration, fromFilename: true)
    }

    private static func identifierKey(_ identifier: AVMetadataIdentifier?) -> AVMetadataKey? {
        guard let raw = identifier?.rawValue.lowercased() else { return nil }
        if raw.hasSuffix("/artist") { return .commonKeyArtist }
        if raw.hasSuffix("/title") { return .commonKeyTitle }
        return nil
    }

    public static func parseFilename(_ name: String) -> (artist: String, title: String) {
        var stem = (name as NSString).deletingPathExtension
        if let range = stem.range(of: #"^(\d{1,3}\s*[-.]\s+|0\d\s+)"#, options: .regularExpression),
           !stem[range.upperBound...].isEmpty {
            stem.removeSubrange(range)
        }
        stem = stem.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
        if let separator = stem.range(of: " - ") {
            let artist = stem[..<separator.lowerBound].trimmingCharacters(in: .whitespaces)
            let title = stem[separator.upperBound...].trimmingCharacters(in: .whitespaces)
            if !artist.isEmpty, !title.isEmpty { return (artist, title) }
        }
        return ("", stem)
    }
}
