@testable import Cratekeeper
import CratekeeperCore
import Foundation
import Testing

@MainActor
@Suite(.serialized)
final class AppFlowTests {
    let root: URL
    let defaults: UserDefaults
    let suiteName = "cratekeeper-tests-\(UUID().uuidString)"

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("cratekeeper-app-\(UUID().uuidString)", isDirectory: true)
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.set(root.appendingPathComponent("no-rekordbox/master.db").path, forKey: Preferences.masterDB)
        for (index, (year, size)) in [(2008, 20_000), (2012, 10_000), (2020, 30_000)].enumerated() {
            try write("Tracks/\(year).mp3", seed: UInt8(index + 1), size: size, year: year)
        }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Picks"), withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    private func write(_ path: String, seed: UInt8, size: Int, year: Int) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31) ^ seed }).write(to: url)
        let date = Calendar(identifier: .gregorian).date(from: DateComponents(timeZone: .gmt, year: year, month: 6, day: 1))!
        try FileManager.default.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: url.path)
    }

    private func openApp() async throws -> AppModel {
        let app = AppModel(defaults: defaults, arguments: [], musicFolder: nil)
        app.open(root)
        await app.library.loadTask?.value
        #expect(app.library.loading == nil)
        return app
    }

    @Test func opensTheLibraryOldAndBigFirst() async throws {
        let app = try await openApp()
        #expect(app.deck.items.map(\.id) == ["Tracks/2008.mp3", "Tracks/2020.mp3", "Tracks/2012.mp3"])
        #expect(app.library.snapshot?.rekordbox.tracks.isEmpty == true)
    }

    @Test func keepDropsTheCardStampsGreenAndLogsHistory() async throws {
        let app = try await openApp()
        let card = try #require(app.deck.currentTrack)

        app.deck.keep(card)

        #expect(app.deck.current?.id == "Tracks/2020.mp3")
        #expect(app.feedback.stamp?.verdict == .keep)
        #expect(app.library.history.first?.kind == .keep)
        app.library.undoLast()
        await app.library.loadTask?.value
        #expect(app.deck.current?.id == "Tracks/2008.mp3")
    }

    @Test func keptTracksStayHiddenAfterRescan() async throws {
        let app = try await openApp()
        app.deck.keep(try #require(app.deck.currentTrack))
        app.library.reload()
        await app.library.loadTask?.value
        #expect(app.deck.items.map(\.id) == ["Tracks/2020.mp3", "Tracks/2012.mp3"])
    }

    @Test func sendAddsTheCloneToTheCard() async throws {
        let app = try await openApp()
        let card = try #require(app.deck.currentTrack)

        app.deck.send(card, to: "Picks")

        #expect(app.deck.currentTrack?.paths == ["Tracks/2008.mp3", "Picks/2008.mp3"])
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("Picks/2008.mp3").path))
    }

    @Test func readOnlyRefusesChangesAndSaysWhy() async throws {
        let app = try await openApp()
        app.library.readOnly = true
        let card = try #require(app.deck.currentTrack)

        app.deck.keep(card)
        app.deck.requestTrash(card)

        #expect(app.deck.current?.id == card.id)
        #expect(app.feedback.confirmation == nil)
        #expect(app.feedback.banner?.isError == true)
        #expect(app.library.history.isEmpty)
    }

    @Test func trashingSeveralCopiesAsksFirst() async throws {
        let app = try await openApp()
        let card = try #require(app.deck.currentTrack).replacingFiles(app.deck.currentTrack!.files + [AudioFile(path: "x.mp3", size: 1, created: .now, modified: .now)])

        app.deck.requestTrash(card)

        #expect(app.feedback.confirmation?.title == "Move all 2 copies to the Trash?")
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("Tracks/2008.mp3").path))
    }

    @Test func modeSwitchReordersTheDeck() async throws {
        let app = try await openApp()
        app.deck.mode = .biggest
        #expect(app.deck.current?.id == "Tracks/2020.mp3")
    }

    @Test func keyCommandsDriveTheDeck() async throws {
        let app = try await openApp()

        #expect(app.run(.skip))
        #expect(app.deck.current?.id == "Tracks/2020.mp3")
        #expect(app.run(.keep))
        #expect(app.feedback.stamp?.verdict == .keep)
        #expect(app.run(.cloneToFolder))
        #expect(app.showFolderSearch)
        #expect(app.run(.expandFolder) == false)
    }

    @Test func shortSwipesSnapBackAndLongSwipesAct() async throws {
        let app = try await openApp()
        app.deck.swipeOffset = 100

        app.deck.finishSwipe(100)
        #expect(app.deck.swipeOffset == 0)
        #expect(app.deck.current?.id == "Tracks/2008.mp3")

        app.deck.finishSwipe(DeckModel.swipeThreshold)
        #expect(app.deck.current?.id == "Tracks/2020.mp3")
        #expect(app.library.history.first?.kind == .keep)
    }
}
