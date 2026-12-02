@testable import CratekeeperCore
import Foundation
import Testing

@Suite(.serialized)
struct ActionTests {
    let fixture: Fixture
    let state: StateStore
    let actions: LibraryActions
    let now = Fixture.date(2026)

    init() throws {
        fixture = try Fixture()
        state = try StateStore(database: .inMemory())
        let now = now
        actions = LibraryActions(root: fixture.root, state: state, now: { now })
    }

    private func setTag(_ url: URL, _ value: String) {
        let data = Data(value.utf8)
        _ = data.withUnsafeBytes { setxattr(url.path, "com.example.cratekeeper-test", $0.baseAddress, data.count, 0, 0) }
    }

    private func tag(_ url: URL) -> String? {
        FileOps.extendedAttributes(of: url)["com.example.cratekeeper-test"].map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func dedupeKeepsPathDatesAndTagsOfTheReplacedFile() throws {
        try fixture.write("House/a.mp3", seed: 9, size: 200_000, date: Fixture.date(2015))
        let target = try fixture.write("Techno/a.mp3", seed: 9, size: 200_000, date: Fixture.date(2009))
        setTag(target, "replaced")
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: target.path)
        let before = FileOps.dates(of: target)
        let inode = try FileManager.default.attributesOfItem(atPath: target.path)[.systemFileNumber] as? Int

        let entry = try actions.dedupe(keeper: "House/a.mp3", replacing: ["Techno/a.mp3"])

        #expect(FileOps.dates(of: target) == before)
        #expect(tag(target) == "replaced")
        #expect((try FileManager.default.attributesOfItem(atPath: target.path)[.posixPermissions] as? Int) == 0o640)
        #expect((try FileManager.default.attributesOfItem(atPath: target.path)[.systemFileNumber] as? Int) != inode)
        #expect(CopyGrouper.identicalBytes(fixture.url("House/a.mp3"), target))
        #expect(state.clonedPaths.contains("Techno/a.mp3"))
        #expect(entry.kind == .dedupe && !entry.canUndo)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.url("Techno").path) == ["a.mp3"])
    }

    @Test func dedupeRefusesFilesThatDiffer() throws {
        try fixture.write("House/a.mp3", seed: 1, size: 200_000)
        try fixture.write("Techno/a.mp3", seed: 2, size: 200_000)
        #expect(throws: FileOpError.self) { try actions.dedupe(keeper: "House/a.mp3", replacing: ["Techno/a.mp3"]) }
        #expect(!CopyGrouper.identicalBytes(fixture.url("House/a.mp3"), fixture.url("Techno/a.mp3")))
    }

    @Test func trashAndUndoRestoresFileAndDates() throws {
        try fixture.write("House/a.mp3", seed: 3, date: Fixture.date(2011))
        let before = FileOps.dates(of: fixture.url("House/a.mp3"))
        let entry = try actions.trash(["House/a.mp3"], summary: "Trashed a")
        #expect(!fixture.exists("House/a.mp3"))
        #expect(actions.lastUndoable()?.id == entry.id)
        #expect(try actions.undo(entry) == nil)
        #expect(fixture.exists("House/a.mp3"))
        #expect(FileOps.dates(of: fixture.url("House/a.mp3")) == before)
        #expect(actions.lastUndoable() == nil)
    }

    @Test func undoAfterTrashWasEmptiedSaysAlreadyGone() throws {
        try fixture.write("House/a.mp3", seed: 4)
        let entry = try actions.trash(["House/a.mp3"], summary: "Trashed a")
        try FileManager.default.removeItem(atPath: entry.payload.moved[0].trashed)
        let note = try actions.undo(entry)
        #expect(note?.contains("already gone") == true)
        #expect(state.actions().first?.undoNote?.contains("already gone") == true)
    }

    @Test func keepHidesForTwoYearsAndUndoRestores() throws {
        try actions.keep(["House/a.mp3"], summary: "Kept a")
        #expect(state.activeKeeps(at: now).contains("House/a.mp3"))
        let later = Calendar.current.date(byAdding: .month, value: 25, to: now)!
        #expect(!state.activeKeeps(at: later).contains("House/a.mp3"))
        _ = try actions.undo(actions.lastUndoable()!)
        #expect(!state.activeKeeps(at: now).contains("House/a.mp3"))
    }

    @Test func favouriteClonesIntoYearFolderAndKeepsForever() throws {
        try fixture.write("House/a.mp3", seed: 5, size: 50_000)
        let c = card("House/a.mp3", size: 50_000, year: 2010)
        let result = try actions.favourite(c)
        #expect(result.clone.path == "2026 favourites/a.mp3")
        #expect(state.cloneLinks["2026 favourites/a.mp3"] == "House/a.mp3")
        #expect(CopyGrouper.identicalBytes(fixture.url("House/a.mp3"), fixture.url("2026 favourites/a.mp3")))
        let farFuture = Calendar.current.date(byAdding: .year, value: 50, to: now)!
        #expect(state.activeKeeps(at: farFuture).isSuperset(of: ["House/a.mp3", "2026 favourites/a.mp3"]))

        _ = try actions.undo(result.entry)
        #expect(state.cloneLinks.isEmpty)
        #expect(!fixture.exists("2026 favourites/a.mp3"))
        #expect(fixture.exists("House/a.mp3"))
        #expect(state.activeKeeps(at: now).isEmpty)
    }

    @Test func sendClonesAndNeverMoves() throws {
        try fixture.write("House/a.mp3", seed: 6)
        let result = try actions.send(card("House/a.mp3", size: 4096, year: 2010), toFolder: "Sets/Warmup")
        #expect(fixture.exists("House/a.mp3"))
        #expect(fixture.exists("Sets/Warmup/a.mp3"))
        #expect(throws: FileOpError.self) { try actions.send(card("House/a.mp3", size: 4096, year: 2010), toFolder: "Sets/Warmup") }
        _ = try actions.undo(result.entry)
        #expect(!fixture.exists("Sets/Warmup/a.mp3"))
    }

    @Test func stateRemembersSettings() throws {
        #expect(Set(state.excludes) == Set(ScanOptions.defaultExcludes))
        try state.setArchive("Mixes", true)
        try state.setPinned(slot: 3, path: "Sets/Peak")
        state.favouritesPattern = "Faves {year}"
        #expect(state.scanOptions.isArchived("Mixes/live.mp3"))
        #expect(!state.scanOptions.isArchived("Mixes2/live.mp3"))
        #expect(state.pinned[3] == "Sets/Peak")
        #expect(state.favouritesFolder(for: now) == "Faves 2026")
        let first = try state.recordFirstSeen(["a.mp3"], at: Fixture.date(2020))
        let second = try state.recordFirstSeen(["a.mp3"], at: Fixture.date(2024))
        #expect(first["a.mp3"] == second["a.mp3"])
    }
}

struct FuzzyMatchTests {
    @Test func ranksTightMatchesFirst() {
        let ranked = FuzzyMatch.rank(["Techno/Peak Time", "House/Deep", "Sets/Peak"], query: "peak")
        #expect(ranked.first == "Sets/Peak")
        #expect(!ranked.contains("House/Deep"))
    }
}
