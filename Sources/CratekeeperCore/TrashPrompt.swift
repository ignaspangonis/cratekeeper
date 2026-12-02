import Foundation

public struct TrashPrompt: Equatable, Sendable {
    public let title: String
    public let lines: [String]
    public let actionLabel: String

    public static func track(_ card: TrackCard) -> TrashPrompt? {
        guard card.files.count > 1 || card.inRekordbox else { return nil }
        var lines = card.files.map { "• \($0.folder.isEmpty ? "(library root)" : $0.folder)" }
        if card.inRekordbox { lines.append(rekordboxLine(plays: card.plays)) }
        return TrashPrompt(
            title: card.files.count > 1 ? "Move all \(card.files.count) copies to the Trash?" : "Move this rekordbox track to the Trash?",
            lines: lines,
            actionLabel: "Move to Trash"
        )
    }

    public static func copy(_ file: AudioFile, of card: TrackCard, inRekordbox: Bool) -> TrashPrompt {
        var lines = ["• \(file.path)"]
        if inRekordbox { lines.append(rekordboxLine(plays: card.plays)) }
        let others = card.files.count - 1
        if others > 0 { lines.append(others == 1 ? "The other copy stays." : "The other \(others) copies stay.") }
        return TrashPrompt(title: "Move this copy to the Trash?", lines: lines, actionLabel: "Move to Trash")
    }

    public static func folder(_ folder: FolderCard) -> TrashPrompt {
        let size = ByteCountFormatter.string(fromByteCount: folder.totalSize, countStyle: .file)
        var lines = ["• \(folder.path)", "\(folder.tracks.count) tracks · \(size)"]
        let inRekordbox = folder.tracks.filter(\.inRekordbox).count
        if inRekordbox > 0 { lines.append("\(inRekordbox) of them are in rekordbox (none played).") }
        let outside = folder.tracks.flatMap(\.files).filter { !$0.path.hasPrefix(folder.path + "/") }.count
        if outside > 0 { lines.append(outside == 1 ? "1 copy outside this folder stays where it is." : "\(outside) copies outside this folder stay where they are.") }
        return TrashPrompt(title: "Move the whole folder to the Trash?", lines: lines, actionLabel: "Move Folder to Trash")
    }

    private static func rekordboxLine(plays: Int) -> String {
        plays > 0
            ? "In rekordbox · played \(plays)×. rekordbox will list it under Missing Files."
            : "In rekordbox, never played. rekordbox will list it under Missing Files."
    }
}
