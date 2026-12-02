import CratekeeperCore
import Foundation
import Testing

struct RekordboxTests {
    let nfd = "Mu\u{0304}zika/Gyvai.mp3"
    let nfc = "M\u{016B}zika/Gyvai.mp3"

    @Test func accentedPathsMatchInEitherUnicodeForm() {
        let library = RekordboxLibrary(source: .none(reason: "test"), tracks: ["/Music/" + nfc: RekordboxTrack(plays: 3)])
        #expect(library.track(atAbsolutePath: "/Music/" + nfd)?.plays == 3)
        #expect(library.track(atAbsolutePath: "/Music/" + nfc)?.plays == 3)

        let snapshot = LibrarySnapshot(root: URL(fileURLWithPath: "/Music"), cards: [], rekordbox: library)
        #expect(snapshot.rekordboxTrack(nfd)?.plays == 3)
    }

    @Test func xmlReadsCollectionTracksOnly() throws {
        let fixture = try Fixture()
        let encoded = ("/Music/" + nfd).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <DJ_PLAYLISTS Version="1.0.0">
          <COLLECTION Entries="2">
            <TRACK TrackID="1" Location="file://localhost\(encoded)" PlayCount="7" Rating="204"/>
            <TRACK TrackID="2" Location="file://localhost/Music/New/b.mp3" PlayCount="0"/>
          </COLLECTION>
          <PLAYLISTS>
            <NODE Type="0" Name="ROOT"><TRACK Key="1"/></NODE>
          </PLAYLISTS>
        </DJ_PLAYLISTS>
        """
        let url = try fixture.write("rekordbox.xml", bytes: Data(xml.utf8))

        let library = RekordboxLibrary(source: .xml(url), tracks: try RekordboxReader.readXML(url))

        #expect(library.tracks.count == 2)
        #expect(library.track(atAbsolutePath: "/Music/" + nfc) == RekordboxTrack(plays: 7, rating: 204))
        #expect(library.track(atAbsolutePath: "/Music/New/b.mp3") == RekordboxTrack(plays: 0))
        #expect(library.playedCount == 1)
    }

    @Test func xmlWithoutACollectionIsAnError() throws {
        let fixture = try Fixture()
        let url = try fixture.write("other.xml", bytes: Data("<?xml version=\"1.0\"?><ROOT/>".utf8))
        #expect(throws: (any Error).self) { try RekordboxReader.readXML(url) }
    }

    @Test func masterDBTakesTheHigherOfPlayCountAndHistory() throws {
        let fixture = try Fixture()
        let url = fixture.url("master.db")
        let db = try SQLiteDatabase(path: url.path, key: RekordboxReader.masterKey)
        try db.execute("""
        CREATE TABLE djmdContent (ID TEXT, FolderPath TEXT, DJPlayCount INTEGER, Rating INTEGER);
        CREATE TABLE djmdSongHistory (ContentID TEXT);
        INSERT INTO djmdContent VALUES ('1', '/Music/a.mp3', 1, 0), ('2', '/Music/b.mp3', 5, 3), ('3', '', 9, 0);
        INSERT INTO djmdSongHistory VALUES ('1'), ('1'), ('1'), ('2');
        """)
        let before = try Data(contentsOf: url)

        let tracks = try RekordboxReader.readMasterDB(url)

        #expect(tracks["/Music/a.mp3"] == RekordboxTrack(plays: 3, rating: 0))
        #expect(tracks["/Music/b.mp3"] == RekordboxTrack(plays: 5, rating: 3))
        #expect(tracks.count == 2)
        #expect(try Data(contentsOf: url) == before)
    }

    @Test func loadFallsBackToXMLAndExplainsWhenBothAreMissing() throws {
        let fixture = try Fixture()
        let missing = fixture.url("none/master.db")
        let xml = try fixture.write("rb.xml", bytes: Data("<DJ_PLAYLISTS><COLLECTION><TRACK Location=\"file://localhost/Music/a.mp3\" PlayCount=\"2\"/></COLLECTION></DJ_PLAYLISTS>".utf8))

        let fromXML = RekordboxReader.load(masterDB: missing, xml: xml)
        #expect(fromXML.source == .xml(xml))
        #expect(fromXML.track(atAbsolutePath: "/Music/a.mp3")?.plays == 2)

        let none = RekordboxReader.load(masterDB: missing, xml: nil)
        #expect(none.tracks.isEmpty)
        #expect(none.sourceDescription.contains("No rekordbox master.db found"))
    }
}
