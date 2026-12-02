@testable import Cratekeeper
import Testing

struct DeckCommandTests {
    @Test(arguments: [
        (UInt16(2), "d", DeckCommand.trash),
        (40, "K", .keep),
        (1, "s", .skip),
        (125, "", .skip),
        (49, " ", .togglePlay),
        (123, "", .seekBack),
        (124, "", .seekForward),
        (3, "f", .favourite),
        (44, "/", .cloneToFolder),
        (17, "t", .expandFolder),
        (36, "\r", .expandFolder),
        (44, "?", .showLegend),
        (20, "3", .sendToPinned(3)),
    ])
    func keysMapToCommands(keyCode: UInt16, characters: String, command: DeckCommand) {
        #expect(DeckCommand(keyCode: keyCode, characters: characters) == command)
    }

    @Test func unknownKeysAndZeroAreIgnored() {
        #expect(DeckCommand(keyCode: 0, characters: "a") == nil)
        #expect(DeckCommand(keyCode: 29, characters: "0") == nil)
    }
}
