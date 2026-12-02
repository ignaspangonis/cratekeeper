import CratekeeperCore
import SwiftUI

struct TrackCardView: View {
    @Environment(AppModel.self) private var model
    @Environment(DeckModel.self) private var deck
    @Environment(LibraryModel.self) private var library
    @Environment(TagModel.self) private var tags
    let card: TrackCard

    var body: some View {
        let cardTags = tags.tags[card.primary.path]
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(cardTags.map { $0.title.isEmpty ? card.primary.name : $0.title } ?? card.primary.name)
                        .font(.title2.weight(.semibold))
                        .lineLimit(2)
                    Text(cardTags.map { $0.artist.isEmpty ? "Unknown artist" : $0.artist } ?? " ")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    if cardTags?.fromFilename == true {
                        Text("No tags; read from the filename").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                Spacer()
                RekordboxBadge(card: card)
            }
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                GridRow {
                    Fact("Size", Format.bytes(card.totalSize) + (card.files.count > 1 ? " (all copies)" : ""))
                    Fact("Created", Format.date(card.oldest))
                }
                GridRow {
                    Fact("Format", [card.primary.fileExtension.uppercased(), cardTags.flatMap { Format.kbps(size: card.primary.size, duration: $0.duration) }].compactMap { $0 }.joined(separator: " · "))
                    Fact("Copies", "\(card.files.count)")
                }
                GridRow {
                    Fact("Length", cardTags.map { Duration.seconds($0.duration).formatted(.time(pattern: .minuteSecond)) } ?? "…")
                    Fact("rekordbox", card.plays > 0 ? "played \(card.plays)×" : card.inRekordbox ? "imported, never played" : "not imported")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(card.files.count == 1 ? "Folder" : "Folders (click one to trash only that copy)")
                    .font(.caption).foregroundStyle(.secondary)
                FlowLayout(spacing: 6) {
                    ForEach(card.files, id: \.path) { file in
                        Button { deck.requestTrashCopy(card, file: file) } label: {
                            Label(file.folder.isEmpty ? "(library root)" : file.folder, systemImage: "folder")
                                .lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                        .help("Move only \(file.path) to the Trash")
                    }
                }
            }
            PlayerBar(card: card)
            HStack {
                Group {
                    Button(role: .destructive) { deck.requestTrash(card) } label: { Label("Trash", systemImage: "trash") }
                    Button { deck.keep(card) } label: { Label("Keep 24 months", systemImage: "checkmark") }
                    Button { deck.favourite(card) } label: { Label("Favourite", systemImage: "star") }
                    Button { model.showFolderSearch = true } label: { Label("Clone to folder…", systemImage: "plus.square.on.square") }
                }
                .disabled(library.readOnly)
                Spacer()
                Button { deck.skip() } label: { Label("Skip", systemImage: "forward") }
            }
            .controlSize(.large)
        }
        .cardStyle()
    }
}

struct RekordboxBadge: View {
    let card: TrackCard

    var body: some View {
        if card.inRekordbox {
            Text(card.plays > 0 ? "in rekordbox · played \(card.plays)×" : "in rekordbox")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(card.plays > 0 ? Color.orange.opacity(0.25) : Color.blue.opacity(0.18), in: Capsule())
        }
    }
}

struct PlayerBar: View {
    @Environment(DeckModel.self) private var deck
    @Environment(LibraryModel.self) private var library
    let card: TrackCard

    var body: some View {
        let player = deck.player
        let active = player.url == library.url(card.primary.path)
        HStack(spacing: 10) {
            Button {
                if let url = library.url(card.primary.path) { player.toggle(url) }
            } label: {
                Image(systemName: active && player.isPlaying ? "pause.fill" : "play.fill").frame(width: 18)
            }
            .buttonStyle(.borderless)
            .help("Play from 30% (space)")
            Text(active ? time(player.position) : "--:--").monospacedDigit().font(.caption)
            ProgressView(value: active && player.duration > 0 ? min(player.position / player.duration, 1) : 0)
            Text(active && player.duration > 0 ? time(player.duration) : "--:--").monospacedDigit().font(.caption)
        }
    }

    private func time(_ seconds: Double) -> String {
        Duration.seconds(seconds.isFinite ? seconds : 0).formatted(.time(pattern: .minuteSecond))
    }
}
