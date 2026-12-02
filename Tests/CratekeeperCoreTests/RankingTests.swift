@testable import CratekeeperCore
import Foundation
import Testing

struct RankingTests {
    @Test func percentilesUseOrdinalRankAndKeepTieOrder() {
        #expect(Ranking.percentiles([30, 10, 20]) == [1, 0, 0.5])
        #expect(Ranking.percentiles([5, 5, 5]) == [0, 0.5, 1])
        #expect(Ranking.percentiles([7]) == [0])
    }

    @Test func oldAndBigTracksComeFirst() {
        let cards = [
            card("new-small.mp3", size: 1, year: 2024),
            card("old-big.mp3", size: 100, year: 2010),
            card("old-small.mp3", size: 2, year: 2011),
            card("new-big.mp3", size: 90, year: 2023),
        ]
        let ranked = Ranking.rank(cards).map(\.id)
        #expect(ranked.first == "old-big.mp3")
        #expect(ranked.last == "new-small.mp3")
    }

    @Test func rekordboxPenalties() {
        let cards = [
            card("played.mp3", size: 100, year: 2010, plays: 3),
            card("known.mp3", size: 99, year: 2010, inRekordbox: true),
            card("unknown.mp3", size: 98, year: 2010),
            card("filler.mp3", size: 1, year: 2024),
        ]
        let ranked = Ranking.rank(cards)
        #expect(ranked.map(\.id) == ["unknown.mp3", "known.mp3", "filler.mp3", "played.mp3"])
        #expect(ranked.last!.score < 0)
        let known = ranked.first { $0.id == "known.mp3" }!
        let unknown = ranked.first { $0.id == "unknown.mp3" }!
        #expect(abs(Ranking.penalty(for: known) - 0.1) < 1e-9)
        #expect(Ranking.penalty(for: unknown) == 0)
    }

    @Test func sizeCountsEveryCopy() {
        let cards = [
            card("single.mp3", size: 60, year: 2015),
            card("a/twice.mp3", size: 40, year: 2015, copies: ["b/twice.mp3"]),
        ]
        #expect(Ranking.rank(cards, mode: .biggest).first?.id == "a/twice.mp3")
    }

    @Test func modesRankByOneSignal() {
        let cards = [
            card("old.mp3", size: 1, year: 2005),
            card("big.mp3", size: 100, year: 2024),
        ]
        #expect(Ranking.rank(cards, mode: .oldest).first?.id == "old.mp3")
        #expect(Ranking.rank(cards, mode: .biggest).first?.id == "big.mp3")
    }

    @Test func ageUsesTheOldestDateAcrossCopiesAndFirstSeen() {
        let old = Fixture.date(2008), new = Fixture.date(2020)
        let group = CopyGroup(files: [
            AudioFile(path: "a.mp3", size: 1, created: new, modified: new),
            AudioFile(path: "b.mp3", size: 1, created: new, modified: Fixture.date(2012)),
        ])
        let cards = Ranking.makeCards(groups: [group], firstSeen: ["a.mp3": old]) { _ in nil }
        #expect(cards[0].oldest == old)
        let playedCards = Ranking.makeCards(groups: [group]) { $0 == "b.mp3" ? RekordboxTrack(plays: 4) : RekordboxTrack() }
        #expect(playedCards[0].plays == 4)
        #expect(playedCards[0].inRekordbox)
    }
}

struct FolderCardTests {
    private func library(folderTracks: Int, played: Bool = false) -> [TrackCard] {
        var cards: [TrackCard] = []
        for index in 0..<folderTracks {
            cards.append(card("Old/Rips/\(index).mp3", size: 1000 + Int64(index), year: 2005, plays: played && index == 0 ? 1 : 0))
        }
        for index in 0..<(folderTracks * 10) {
            cards.append(card("New/\(index).mp3", size: Int64(index % 500), year: 2024))
        }
        return cards
    }

    @Test func folderWithManyTopTracksBecomesOneCard() {
        let deck = Deck.build(cards: library(folderTracks: 25), mode: .combined)
        #expect(deck.folderCards.map(\.path) == ["Old/Rips"])
        #expect(deck.folderCards[0].topHits == 25)
        guard case .folder(let folder) = deck.items.first else { Issue.record("first item is not a folder card"); return }
        #expect(folder.tracks.count == 25)
        #expect(!deck.items.contains { if case .track(let c) = $0 { return c.id.hasPrefix("Old/") } else { return false } })
    }

    @Test func topLevelFoldersNeverBecomeCards() {
        let cards = library(folderTracks: 25).map { c in
            card(c.id.replacingOccurrences(of: "Old/Rips/", with: "Old/"), size: c.totalSize, year: Calendar.current.component(.year, from: c.oldest))
        }
        #expect(FolderCards.find(in: Ranking.rank(cards)).isEmpty)
    }

    @Test func tooFewTracksOrAnyPlayMeansNoCard() {
        #expect(Deck.build(cards: library(folderTracks: 19), mode: .combined).folderCards.isEmpty)
        #expect(Deck.build(cards: library(folderTracks: 25, played: true), mode: .combined).folderCards.isEmpty)
    }

    @Test func expandingAFolderPutsItsTracksInTheDeck() {
        let deck = Deck.build(cards: library(folderTracks: 25), mode: .combined, expandedFolders: ["Old/Rips"])
        guard case .track(let first) = deck.items.first else { Issue.record("expected a track"); return }
        #expect(first.id.hasPrefix("Old/Rips/"))
    }

    @Test func folderCardsOnlyInCombinedMode() {
        #expect(Deck.build(cards: library(folderTracks: 25), mode: .oldest).folderCards.isEmpty)
    }

    @Test func keptTracksAreHidden() {
        let cards = [card("a.mp3", size: 2, year: 2010), card("b.mp3", size: 1, year: 2010, copies: ["c/b.mp3"])]
        let deck = Deck.build(cards: cards, mode: .combined, hidden: ["c/b.mp3"])
        #expect(deck.items.map(\.id) == ["a.mp3"])
    }
}
