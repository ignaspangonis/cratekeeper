@testable import CratekeeperCore
import Foundation
import Testing

struct ScanAndGroupTests {
    @Test func scanSkipsExcludesArchivesHiddenAndNonAudio() throws {
        let fixture = try Fixture()
        try fixture.write("House/a.mp3", seed: 1)
        try fixture.write("House/notes.txt", seed: 2)
        try fixture.write("Music.musiclibrary/b.mp3", seed: 3)
        try fixture.write("Previous Libraries 2/c.mp3", seed: 4)
        try fixture.write("PIONEER/d.mp3", seed: 5)
        try fixture.write(".cratekeeper/e.mp3", seed: 6)
        try fixture.write("_FLAC Archive/f.flac", seed: 7)
        try fixture.write("Techno/Deep/g.FLAC", seed: 8)
        let options = ScanOptions(excludePatterns: ScanOptions.defaultExcludes, archiveFolders: ["_FLAC Archive"])
        let paths = LibraryScanner.scan(root: fixture.root, options: options).map(\.path).sorted()
        #expect(paths == ["House/a.mp3", "Techno/Deep/g.FLAC"])
    }

    @Test func groupsCopiesBySizeAndQuickHash() throws {
        let fixture = try Fixture()
        try fixture.write("A/one.mp3", seed: 1, size: 300_000)
        try fixture.write("B/one copy.mp3", seed: 1, size: 300_000)
        try fixture.write("C/same size.mp3", seed: 2, size: 300_000)
        try fixture.write("E/other.mp3", seed: 3, size: 1000)
        try fixture.write("F/small twin.mp3", seed: 3, size: 1000)
        let files = LibraryScanner.scan(root: fixture.root, options: ScanOptions(excludePatterns: [], archiveFolders: []))
        let groups = CopyGrouper.group(files, root: fixture.root).map { Set($0.paths) }
        #expect(Set(groups) == [["A/one.mp3", "B/one copy.mp3"], ["C/same size.mp3"], ["E/other.mp3", "F/small twin.mp3"]])
    }

    @Test func fullCompareCatchesWhatTheQuickHashMisses() throws {
        let fixture = try Fixture()
        try fixture.write("A/one.mp3", seed: 1, size: 300_000)
        try fixture.write("B/one.mp3", seed: 1, size: 300_000)
        var middleDiffers = Fixture.bytes(seed: 1, size: 300_000)
        middleDiffers[150_000] ^= 0xFF
        try fixture.write("D/one.mp3", bytes: middleDiffers)
        #expect(CopyGrouper.identicalBytes(fixture.url("A/one.mp3"), fixture.url("B/one.mp3")))
        #expect(!CopyGrouper.identicalBytes(fixture.url("A/one.mp3"), fixture.url("D/one.mp3")))
    }

    @Test func filenameFallback() {
        #expect(TagReader.parseFilename("01 - Artist - Title (Extended Mix).mp3") == ("Artist", "Title (Extended Mix)"))
        #expect(TagReader.parseFilename("808 State - Pacific.mp3") == ("808 State", "Pacific"))
        #expect(TagReader.parseFilename("03. Some_Artist - Some_Title.flac") == ("Some Artist", "Some Title"))
        #expect(TagReader.parseFilename("Untitled.wav") == ("", "Untitled"))
    }
}

struct DuplicateTests {
    @Test func sameFolderCopiesSuggestTrashAndCrossFolderCopiesSuggestClones() {
        let c = card("House/a.mp3", size: 10, year: 2010, copies: ["House/sub/a.mp3", "Techno/a.mp3"])
        let result = Duplicates.exact([c], cloneLinks: [:]) { $0 == "House/sub/a.mp3" ? RekordboxTrack(plays: 2) : nil }
        #expect(result.count == 1)
        #expect(result[0].keeper.path == "House/sub/a.mp3")
        #expect(result[0].trashSuggestions.map(\.path) == ["House/a.mp3"])
        #expect(result[0].cloneTargets.map(\.path) == ["Techno/a.mp3"])
    }

    @Test func alreadyClonedCopiesDropOut() {
        let c = card("House/a.mp3", size: 10, year: 2010, copies: ["Techno/a.mp3"])
        #expect(Duplicates.exact([c], cloneLinks: ["Techno/a.mp3": "House/a.mp3"]) { _ in nil }.isEmpty)
        #expect(Duplicates.exact([c], cloneLinks: ["House/a.mp3": "Techno/a.mp3"]) { _ in nil }.isEmpty)
        let third = card("House/a.mp3", size: 10, year: 2010, copies: ["Techno/a.mp3", "Trance/a.mp3"])
        let result = Duplicates.exact([third], cloneLinks: ["Techno/a.mp3": "House/a.mp3"]) { _ in nil }
        #expect(result.first?.keeper.path == "House/a.mp3")
        #expect(result.first?.cloneTargets.map(\.path) == ["Trance/a.mp3"])
    }

    @Test func titleNormalisation() {
        #expect(Duplicates.recordingTitle("Strings of Life (Original Mix)") == Duplicates.recordingTitle("Strings Of Life"))
        #expect(Duplicates.recordingTitle("Track (2012 Remaster)") == Duplicates.recordingTitle("track"))
        #expect(Duplicates.baseTitle("Track (Dub)") == Duplicates.baseTitle("Track - Vocal Version"))
    }

    @Test func nearDuplicateTiers() {
        let lossy = card("a/track.mp3", size: 8_000_000, year: 2010)
        let lossless = card("b/track.flac", size: 40_000_000, year: 2012)
        let played = card("c/track.mp3", size: 7_000_000, year: 2015, plays: 5)
        let dub = card("d/track dub.mp3", size: 9_000_000, year: 2011)
        let tags: [String: TrackTags] = [
            "a/track.mp3": TrackTags(artist: "Artist", title: "Track (Original Mix)", duration: 300, fromFilename: false),
            "b/track.flac": TrackTags(artist: "artist", title: "Track", duration: 301.5, fromFilename: false),
            "c/track.mp3": TrackTags(artist: "Artist", title: "Track", duration: 299, fromFilename: false),
            "d/track dub.mp3": TrackTags(artist: "Artist", title: "Track (Dub)", duration: 420, fromFilename: false),
        ]
        let groups = Duplicates.near([lossy, lossless, played, dub], tags: tags) { _ in nil }
        let same = groups.first { $0.tier == .sameRecording }
        #expect(Set(same?.cards.map(\.id) ?? []) == ["a/track.mp3", "b/track.flac", "c/track.mp3"])
        #expect(same?.suggestedKeeper == "c/track.mp3")
        let versions = groups.first { $0.tier == .versions }
        #expect(versions?.suggestedKeeper == nil)
        #expect(versions?.cards.count == 4)

        let unplayed = Duplicates.near([lossy, lossless], tags: tags) { _ in nil }
        #expect(unplayed.first?.suggestedKeeper == "b/track.flac")
    }
}
