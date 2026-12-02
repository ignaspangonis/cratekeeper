import CratekeeperCore
import SwiftUI

struct HistoryView: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if library.history.isEmpty {
            ContentUnavailableView("No actions yet", systemImage: "clock", description: Text("Trash, keep, favourite, clone and dedupe actions show up here. Each one can be undone."))
        } else {
            List(library.history) { entry in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: icon(entry.kind)).frame(width: 20).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.summary).strikethrough(entry.undoneAt != nil)
                        Text(details(entry)).font(.caption).foregroundStyle(.secondary)
                        if let note = entry.undoNote {
                            Text(note).font(.caption).foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                    if entry.canUndo {
                        Button("Undo") { library.undo(entry) }.disabled(library.readOnly)
                    } else if entry.undoneAt != nil {
                        Text("Undone").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Record only").font(.caption).foregroundStyle(.secondary)
                            .help("Each clone is a full, independent file, so there is nothing to undo.")
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func details(_ entry: ActionEntry) -> String {
        var parts = [entry.date.formatted(date: .abbreviated, time: .shortened)]
        let payload = entry.payload
        if !payload.moved.isEmpty { parts.append("\(payload.moved.count) item\(payload.moved.count == 1 ? "" : "s") in the Trash") }
        if !payload.clones.isEmpty { parts.append(payload.clones.map(\.destination).joined(separator: ", ")) }
        if !payload.dedupes.isEmpty { parts.append(payload.dedupes.count == 1 ? "1 copy now shares blocks" : "\(payload.dedupes.count) copies now share blocks") }
        if let undone = entry.undoneAt { parts.append("undone \(undone.formatted(date: .abbreviated, time: .shortened))") }
        return parts.joined(separator: " · ")
    }

    private func icon(_ kind: ActionKind) -> String {
        switch kind {
        case .trash, .trashFolder: return "trash"
        case .keep, .keepFolder: return "checkmark"
        case .favourite: return "star"
        case .sendToFolder: return "plus.square.on.square"
        case .dedupe: return "square.on.square"
        }
    }
}
