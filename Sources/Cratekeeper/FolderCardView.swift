import CratekeeperCore
import SwiftUI

struct FolderCardView: View {
    @Environment(DeckModel.self) private var deck
    @Environment(LibraryModel.self) private var library
    let folder: FolderCard

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Whole folder", systemImage: "folder.fill").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(folder.path).font(.title2.weight(.semibold))
            Text("\(folder.tracks.count) tracks · \(Format.bytes(folder.totalSize)) · \(years) · no plays in rekordbox · \(folder.topHits) of them rank in the top 10%")
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(folder.tracks.prefix(200)) { track in
                        HStack {
                            Text(track.primary.path.dropFirst(folder.path.count + 1)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(Format.bytes(track.totalSize)).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .font(.callout)
                    }
                }
            }
            .frame(maxHeight: 260)
            HStack {
                Button(role: .destructive) { deck.requestTrashFolder(folder) } label: { Label("Trash folder", systemImage: "trash") }
                    .disabled(library.readOnly)
                Button { deck.keepFolder(folder) } label: { Label("Keep folder", systemImage: "checkmark") }
                    .disabled(library.readOnly)
                Button { deck.expandFolder(folder) } label: { Label("Go track by track", systemImage: "list.bullet") }
                Spacer()
                Button { deck.skip() } label: { Label("Skip", systemImage: "forward") }
            }
            .controlSize(.large)
        }
        .cardStyle()
    }

    private var years: String {
        guard let range = folder.years else { return "" }
        return range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)–\(range.upperBound)"
    }
}
