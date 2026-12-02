import CratekeeperCore
import Foundation
import Testing

struct DeckStateTests {
    private func deck(_ cards: [TrackCard], mode: RankMode = .oldest) -> DeckState {
        DeckState(snapshot: LibrarySnapshot(root: URL(fileURLWithPath: "/library"), cards: cards), mode: mode)
    }

    private func folderDeck() -> DeckState {
        let old = (0..<30).map { card("Old/Set/\($0).mp3", size: 9_000_000, year: 2008) }
        let new = (0..<270).map { card("New/\($0).mp3", size: 1_000, year: 2024) }
        return deck(old + new, mode: .combined)
    }

    @Test func dropRemovesOnlyFromTheDeck() {
        var state = deck([card("a.mp3", size: 1, year: 2010), card("b.mp3", size: 1, year: 2020)])
        state.drop("a.mp3")
        #expect(state.items.map(\.id) == ["b.mp3"])
        #expect(state.cards.count == 2)
    }

    @Test func skipMovesTheCurrentCardToTheEnd() {
        var state = deck([card("a.mp3", size: 1, year: 2010), card("b.mp3", size: 1, year: 2020)])
        state.skip()
        #expect(state.items.map(\.id) == ["b.mp3", "a.mp3"])
    }

    @Test func removingSomeCopiesKeepsTheCardWithTheRest() {
        var state = deck([card("A/a.mp3", size: 5, year: 2010, copies: ["B/a.mp3"])])
        state.removeFiles(["A/a.mp3"], from: "A/a.mp3")
        #expect(state.cards.map(\.paths) == [["B/a.mp3"]])
        #expect(state.currentTrack?.paths == ["B/a.mp3"])
    }

    @Test func removingEveryCopyRemovesTheCard() {
        var state = deck([card("A/a.mp3", size: 5, year: 2010, copies: ["B/a.mp3"]), card("c.mp3", size: 5, year: 2020)])
        state.removeFiles(["A/a.mp3", "B/a.mp3"], from: "A/a.mp3")
        #expect(state.cards.map(\.id) == ["c.mp3"])
        #expect(state.items.map(\.id) == ["c.mp3"])
    }

    @Test func addingACloneShowsOnTheCard() {
        var state = deck([card("A/a.mp3", size: 5, year: 2010)])
        state.add(AudioFile(path: "Picks/a.mp3", size: 5, created: Fixture.date(2026), modified: Fixture.date(2026)), to: "A/a.mp3")
        #expect(state.currentTrack?.paths == ["A/a.mp3", "Picks/a.mp3"])
        #expect(state.cards.first?.paths == ["A/a.mp3", "Picks/a.mp3"])
    }

    @Test func removingAFolderDropsItsCardAndItsFilesEverywhere() {
        var state = folderDeck()
        let outside = card("New/copy.mp3", size: 1_000, year: 2024, copies: ["Old/Set/copy.mp3"])
        state = deck(state.cards + [outside], mode: .combined)
        #expect(state.current?.id == "folder:Old/Set")

        state.removeFolder("Old/Set")

        #expect(!state.items.contains { $0.id == "folder:Old/Set" })
        #expect(!state.cards.flatMap(\.paths).contains { $0.hasPrefix("Old/Set/") })
        let survivor = state.items.compactMap { item -> TrackCard? in
            if case .track(let card) = item, card.id == "New/copy.mp3" { return card }
            return nil
        }
        #expect(survivor.map(\.paths) == [["New/copy.mp3"]])
    }

    @Test func expandingAFolderSurvivesARebuild() {
        var state = folderDeck()
        guard case .folder(let folder) = state.current else {
            Issue.record("Expected a folder card first")
            return
        }
        state.expand(folder, hidden: ["Old/Set/0.mp3"])
        #expect(state.items.prefix(29).allSatisfy { $0.id.hasPrefix("Old/Set/") })
        #expect(!state.items.contains { $0.id == "Old/Set/0.mp3" })

        state.rebuild(hidden: [])
        #expect(!state.items.contains { $0.id == folder.id })
        #expect(state.items.contains { $0.id == "Old/Set/0.mp3" })
    }

    @Test func rebuildChangesModeAndHidesKeptTracks() {
        var state = deck([card("old.mp3", size: 1, year: 2005), card("big.mp3", size: 100, year: 2020)])
        #expect(state.current?.id == "old.mp3")
        state.rebuild(mode: .biggest, hidden: ["old.mp3"])
        #expect(state.mode == .biggest)
        #expect(state.items.map(\.id) == ["big.mp3"])
    }
}
