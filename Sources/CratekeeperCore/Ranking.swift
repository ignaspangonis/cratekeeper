import Foundation

public enum Ranking {
    public static let ageWeight = 0.45
    public static let sizeWeight = 0.45
    public static let unplayedPenalty = 0.1
    public static let playedPenalty = 1.0

    public static func makeCards(
        groups: [CopyGroup],
        firstSeen: [String: Date] = [:],
        rekordbox: (String) -> RekordboxTrack?
    ) -> [TrackCard] {
        groups.map { group in
            var oldest = Date.distantFuture
            var inRekordbox = false
            var plays = 0
            for file in group.files {
                oldest = min(oldest, file.oldestDate, firstSeen[file.path] ?? .distantFuture)
                if let track = rekordbox(file.path) {
                    inRekordbox = true
                    plays = max(plays, track.plays)
                }
            }
            return TrackCard(group: group, oldest: oldest, inRekordbox: inRekordbox, plays: plays)
        }
    }

    public static func percentiles(_ values: [Double]) -> [Double] {
        guard values.count > 1 else { return values.map { _ in 0 } }
        let order = values.indices.sorted { values[$0] != values[$1] ? values[$0] < values[$1] : $0 < $1 }
        var result = [Double](repeating: 0, count: values.count)
        let denominator = Double(values.count - 1)
        for (rank, index) in order.enumerated() {
            result[index] = Double(rank) / denominator
        }
        return result
    }

    public static func penalty(for card: TrackCard) -> Double {
        if card.plays > 0 { return playedPenalty }
        if card.inRekordbox { return unplayedPenalty }
        return 0
    }

    public static func rank(_ cards: [TrackCard], mode: RankMode = .combined) -> [TrackCard] {
        let agePercentiles = percentiles(cards.map { -$0.oldest.timeIntervalSince1970 })
        let sizePercentiles = percentiles(cards.map { Double($0.totalSize) })
        var scored = cards
        for index in scored.indices {
            let base: Double
            switch mode {
            case .combined: base = ageWeight * agePercentiles[index] + sizeWeight * sizePercentiles[index]
            case .oldest: base = agePercentiles[index]
            case .biggest: base = sizePercentiles[index]
            }
            scored[index].score = base - penalty(for: scored[index])
        }
        return scored.indices
            .sorted { scored[$0].score != scored[$1].score ? scored[$0].score > scored[$1].score : $0 < $1 }
            .map { scored[$0] }
    }
}

public enum FolderCards {
    public static let minimumTopHits = 20
    public static let minimumShare = 0.5
    public static let topFraction = 0.1

    static func ancestors(of path: String) -> [String] {
        let parts = (path as NSString).deletingLastPathComponent.split(separator: "/").map(String.init)
        guard parts.count >= 2 else { return [] }
        return (2...parts.count).map { parts[0..<$0].joined(separator: "/") }
    }

    public static func find(in ranked: [TrackCard]) -> [FolderCard] {
        let topIDs = Set(ranked.prefix(ranked.count / 10).map(\.id))
        var members: [String: [TrackCard]] = [:]
        for card in ranked {
            for folder in ancestors(of: card.primary.path) {
                members[folder, default: []].append(card)
            }
        }
        var chosen: [FolderCard] = []
        let candidates = members.keys.sorted {
            let depthA = $0.split(separator: "/").count, depthB = $1.split(separator: "/").count
            return depthA != depthB ? depthA < depthB : $0 < $1
        }
        for folder in candidates {
            if chosen.contains(where: { folder.hasPrefix($0.path + "/") }) { continue }
            let tracks = members[folder]!
            let hits = tracks.filter { topIDs.contains($0.id) }.count
            guard hits >= minimumTopHits,
                  Double(hits) / Double(tracks.count) >= minimumShare,
                  !tracks.contains(where: { $0.plays > 0 }) else { continue }
            chosen.append(FolderCard(path: folder, tracks: tracks, topHits: hits))
        }
        return chosen.sorted { $0.topHits > $1.topHits }
    }

    public static func contains(_ folder: FolderCard, card: TrackCard) -> Bool {
        card.primary.path.hasPrefix(folder.path + "/")
    }
}
