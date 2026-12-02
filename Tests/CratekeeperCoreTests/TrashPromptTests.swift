import CratekeeperCore
import Testing

struct TrashPromptTests {
    @Test func aLoneTrackOutsideRekordboxNeedsNoPrompt() {
        #expect(TrashPrompt.track(card("A/a.mp3", size: 1, year: 2010)) == nil)
    }

    @Test func severalCopiesListEveryFolder() throws {
        let prompt = try #require(TrashPrompt.track(card("A/a.mp3", size: 1, year: 2010, copies: ["B/a.mp3", "a.mp3"])))
        #expect(prompt.title == "Move all 3 copies to the Trash?")
        #expect(prompt.lines == ["• A", "• B", "• (library root)"])
    }

    @Test(arguments: [
        (0, "In rekordbox, never played. rekordbox will list it under Missing Files."),
        (4, "In rekordbox · played 4×. rekordbox will list it under Missing Files."),
    ])
    func rekordboxTracksWarnAboutMissingFiles(plays: Int, warning: String) throws {
        let prompt = try #require(TrashPrompt.track(card("A/a.mp3", size: 1, year: 2010, plays: plays, inRekordbox: true)))
        #expect(prompt.title == "Move this rekordbox track to the Trash?")
        #expect(prompt.lines == ["• A", warning])
    }

    @Test(arguments: [(0, nil), (1, "The other copy stays."), (2, "The other 2 copies stay.")] as [(Int, String?)])
    func trashingOneCopySaysHowManyStay(others: Int, line: String?) {
        let copies = (0..<others).map { "C\($0)/a.mp3" }
        let track = card("A/a.mp3", size: 1, year: 2010, copies: copies)
        let prompt = TrashPrompt.copy(track.primary, of: track, inRekordbox: false)
        #expect(prompt.title == "Move this copy to the Trash?")
        #expect(prompt.lines == ["• A/a.mp3"] + [line].compactMap { $0 })
    }

    @Test func folderPromptCountsRekordboxTracksAndOutsideCopies() {
        let folder = FolderCard(path: "Old", tracks: [
            card("Old/a.mp3", size: 1_000_000, year: 2008, inRekordbox: true),
            card("Old/b.mp3", size: 1_000_000, year: 2008, copies: ["New/b.mp3", "Other/b.mp3"]),
        ], topHits: 1)
        let prompt = TrashPrompt.folder(folder)
        #expect(prompt.actionLabel == "Move Folder to Trash")
        #expect(prompt.lines.count == 4)
        #expect(prompt.lines[0] == "• Old")
        #expect(prompt.lines[1].hasPrefix("2 tracks · "))
        #expect(prompt.lines[2] == "1 of them are in rekordbox (none played).")
        #expect(prompt.lines[3] == "2 copies outside this folder stay where they are.")
    }

    @Test func folderPromptStaysShortWithNothingToWarnAbout() {
        let folder = FolderCard(path: "Old", tracks: [card("Old/a.mp3", size: 1, year: 2008)], topHits: 0)
        #expect(TrashPrompt.folder(folder).lines.count == 2)
    }
}
