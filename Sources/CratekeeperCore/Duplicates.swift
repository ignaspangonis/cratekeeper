import Foundation

public struct ExactDuplicate: Identifiable, Hashable, Sendable {
    public let card: TrackCard
    public let keeper: AudioFile
    public let trashSuggestions: [AudioFile]
    public let cloneTargets: [AudioFile]

    public var id: String { card.id }
    public var isSameFolder: Bool { !trashSuggestions.isEmpty }
    public var reclaimable: Int64 { (trashSuggestions + cloneTargets).reduce(0) { $0 + $1.size } }
}

public struct NearDuplicate: Identifiable, Hashable, Sendable {
    public enum Tier: Hashable, Sendable {
        case sameRecording
        case versions
    }

    public let tier: Tier
    public let key: String
    public let cards: [TrackCard]
    public let suggestedKeeper: String?

    public var id: String { "\(tier)-\(key)" }
}

public enum Duplicates {
    public static func exact(
        _ cards: [TrackCard],
        cloneLinks: [String: String],
        rekordbox: (String) -> RekordboxTrack?
    ) -> [ExactDuplicate] {
        cards.compactMap { card -> ExactDuplicate? in
            guard card.files.count > 1 else { return nil }
            let keeper = preferredCopy(card.files, rekordbox: rekordbox)
            var trash: [AudioFile] = []
            var survivors: [AudioFile] = []
            for (_, copies) in Dictionary(grouping: card.files, by: \.topFolder) {
                let local = copies.contains(keeper) ? keeper : preferredCopy(copies, rekordbox: rekordbox)
                survivors.append(local)
                trash.append(contentsOf: copies.filter { $0 != local })
            }
            let keeperFamily = cloneFamily(keeper.path, cloneLinks)
            let clones = survivors.filter { $0 != keeper && cloneFamily($0.path, cloneLinks) != keeperFamily }.sorted { $0.path < $1.path }
            guard !trash.isEmpty || !clones.isEmpty else { return nil }
            return ExactDuplicate(card: card, keeper: keeper, trashSuggestions: trash.sorted { $0.path < $1.path }, cloneTargets: clones)
        }
        .sorted { $0.reclaimable > $1.reclaimable }
    }

    static func cloneFamily(_ path: String, _ links: [String: String]) -> String {
        var current = path
        var seen: Set<String> = [path]
        while let source = links[current], seen.insert(source).inserted { current = source }
        return current
    }

    public static func preferredCopy(_ files: [AudioFile], rekordbox: (String) -> RekordboxTrack?) -> AudioFile {
        files.max { a, b in
            let ra = rekordbox(a.path), rb = rekordbox(b.path)
            let pa = ra?.plays ?? -1, pb = rb?.plays ?? -1
            if pa != pb { return pa < pb }
            return a.path > b.path
        }!
    }

    static let mixTagPattern = #"\s*[\(\[]\s*(original|extended|radio|club|album|single)?\s*(mix|edit|version|remaster(ed)?(\s*\d{4})?|\d{4}\s*remaster(ed)?)\s*[\)\]]"#
    static let trailingMixPattern = #"\s+-\s+(original|extended|radio)\s+(mix|edit)$"#

    public static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    public static func recordingTitle(_ title: String) -> String {
        var result = title.lowercased()
        result = result.replacingOccurrences(of: mixTagPattern, with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: trailingMixPattern, with: "", options: .regularExpression)
        return normalize(result)
    }

    public static func baseTitle(_ title: String) -> String {
        var result = title.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        if let dash = result.range(of: " - ", options: .backwards) { result = String(result[..<dash.lowerBound]) }
        return normalize(result)
    }

    public static func near(
        _ cards: [TrackCard],
        tags: [String: TrackTags],
        rekordbox: (String) -> RekordboxTrack?,
        tolerance: Double = 2
    ) -> [NearDuplicate] {
        var byRecording: [String: [(TrackCard, TrackTags)]] = [:]
        var byBase: [String: [(TrackCard, TrackTags)]] = [:]
        for card in cards {
            guard let tag = tags[card.primary.path], !tag.artist.isEmpty, !tag.title.isEmpty, tag.duration > 0 else { continue }
            let artist = normalize(tag.artist)
            byRecording[artist + "|" + recordingTitle(tag.title), default: []].append((card, tag))
            byBase[artist + "|" + baseTitle(tag.title), default: []].append((card, tag))
        }
        var results: [NearDuplicate] = []
        for (key, members) in byRecording where members.count > 1 {
            for cluster in durationClusters(members, tolerance: tolerance) where cluster.count > 1 {
                let cards = cluster.map(\.0)
                results.append(NearDuplicate(tier: .sameRecording, key: key, cards: cards, suggestedKeeper: suggestKeeper(cards, rekordbox: rekordbox)))
            }
        }
        for (key, members) in byBase where members.count > 1 {
            guard durationClusters(members, tolerance: tolerance).count > 1 else { continue }
            results.append(NearDuplicate(tier: .versions, key: key, cards: members.map(\.0), suggestedKeeper: nil))
        }
        return results.sorted { a, b in
            if a.tier != b.tier { return a.tier == .sameRecording }
            return a.cards.reduce(0) { $0 + $1.totalSize } > b.cards.reduce(0) { $0 + $1.totalSize }
        }
    }

    static func durationClusters(_ members: [(TrackCard, TrackTags)], tolerance: Double) -> [[(TrackCard, TrackTags)]] {
        let sorted = members.sorted { $0.1.duration < $1.1.duration }
        var clusters: [[(TrackCard, TrackTags)]] = []
        for member in sorted {
            if let last = clusters.last?.last, member.1.duration - last.1.duration <= tolerance {
                clusters[clusters.count - 1].append(member)
            } else {
                clusters.append([member])
            }
        }
        return clusters
    }

    static func suggestKeeper(_ cards: [TrackCard], rekordbox: (String) -> RekordboxTrack?) -> String? {
        if let played = cards.filter({ $0.plays > 0 }).max(by: { $0.plays < $1.plays }) {
            return played.id
        }
        return cards.max { $0.primary.isLossless == $1.primary.isLossless ? $0.primary.size < $1.primary.size : !$0.primary.isLossless }?.id
    }
}
