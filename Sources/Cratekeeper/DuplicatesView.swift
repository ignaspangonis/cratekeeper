import CratekeeperCore
import SwiftUI

struct DuplicatesView: View {
    @State private var tab = Tab.exact

    enum Tab: String, CaseIterable, Identifiable {
        case exact = "Exact copies"
        case near = "Near duplicates"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            switch tab {
            case .exact: ExactDuplicatesList()
            case .near: NearDuplicatesList()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(20)
    }
}

private struct ExactDuplicatesList: View {
    @Environment(LibraryModel.self) private var library
    @Environment(DuplicatesModel.self) private var model

    var body: some View {
        let duplicates = model.exact
        let sameFolder = duplicates.filter(\.isSameFolder)
        let crossFolder = duplicates.filter { !$0.cloneTargets.isEmpty }
        let cloneSavings = crossFolder.reduce(Int64(0)) { $0 + $1.cloneTargets.reduce(0) { $0 + $1.size } }
        List {
            Section {
                ForEach(sameFolder) { duplicate in
                    DuplicateRow(duplicate: duplicate, files: duplicate.trashSuggestions, verb: "Trash extras") {
                        model.requestTrashExtras(duplicate)
                    }
                }
            } header: {
                Text("Copies inside one top-level folder · \(Format.groups(sameFolder.count)) · suggested: trash the extras, keep the copy rekordbox knows")
            }
            Section {
                ForEach(crossFolder) { duplicate in
                    DuplicateRow(duplicate: duplicate, files: duplicate.cloneTargets, verb: "Clone") {
                        model.dedupe(duplicate)
                    }
                }
            } header: {
                HStack {
                    Text("Copies across top-level folders · \(Format.groups(crossFolder.count)) · cloning frees \(Format.bytes(cloneSavings))")
                    Spacer()
                    Button(model.busy ? "Cloning…" : "Clone all") {
                        model.requestDedupeAll(crossFolder, savings: cloneSavings)
                    }
                    .disabled(library.readOnly || model.busy || crossFolder.isEmpty)
                }
            }
        }
    }
}

private struct DuplicateRow: View {
    @Environment(LibraryModel.self) private var library
    @Environment(DuplicatesModel.self) private var model
    let duplicate: ExactDuplicate
    let files: [AudioFile]
    let verb: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(duplicate.keeper.name).fontWeight(.medium).lineLimit(1)
                    RekordboxBadge(card: duplicate.card)
                }
                Text("keep  \(duplicate.keeper.path)").font(.caption.monospaced()).foregroundStyle(.green).lineLimit(1).truncationMode(.middle)
                ForEach(files, id: \.path) { file in
                    Text("\(verb == "Clone" ? "clone" : "trash")  \(file.path)").font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            Text(Format.bytes(files.reduce(0) { $0 + $1.size })).monospacedDigit().foregroundStyle(.secondary)
            Button(verb, action: action).disabled(library.readOnly || model.busy)
        }
        .padding(.vertical, 3)
    }
}

private struct NearDuplicatesList: View {
    @Environment(LibraryModel.self) private var library
    @Environment(TagModel.self) private var tags
    @Environment(DuplicatesModel.self) private var model

    var body: some View {
        if let progress = tags.progress {
            VStack(alignment: .leading) {
                ProgressView(value: Double(progress.done), total: Double(progress.total))
                Text("Reading tags \(progress.done) of \(progress.total)").foregroundStyle(.secondary)
            }
        } else if let cards = library.deck?.cards, tags.isReady(for: cards) {
            let groups = model.near(tags: tags.tags)
            let same = groups.filter { $0.tier == .sameRecording }
            let versions = groups.filter { $0.tier == .versions }
            List {
                Section("Same recording · same artist and title, length within 2 s · \(Format.groups(same.count))") {
                    ForEach(same) { NearRow(group: $0) }
                }
                Section("Versions · same artist and base title, different length · \(Format.groups(versions.count)) · you judge") {
                    ForEach(versions) { NearRow(group: $0) }
                }
            }
        } else {
            ContentUnavailableView {
                Label("Tags needed", systemImage: "tag")
            } description: {
                Text("Near duplicates match on artist, title and length. Reading every track's tags takes a minute or two the first time; later runs use the cache.")
            } actions: {
                Button("Read tags") { tags.readAll() }
            }
        }
    }
}

private struct NearRow: View {
    @Environment(LibraryModel.self) private var library
    @Environment(TagModel.self) private var tags
    @Environment(DuplicatesModel.self) private var model
    let group: NearDuplicate

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(group.cards) { card in
                let cardTags = tags.tags[card.primary.path]
                HStack {
                    Image(systemName: group.suggestedKeeper == card.id ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(group.suggestedKeeper == card.id ? .green : .secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(cardTags?.artist ?? "") – \(cardTags?.title ?? card.primary.name)").lineLimit(1)
                        Text(card.primary.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    RekordboxBadge(card: card)
                    Text([card.primary.fileExtension.uppercased(), cardTags.flatMap { Format.kbps(size: card.primary.size, duration: $0.duration) }, cardTags.map { Duration.seconds($0.duration).formatted(.time(pattern: .minuteSecond)) }].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    Button("Trash") { model.requestTrash(card.files, of: card) }
                        .disabled(library.readOnly || group.suggestedKeeper == card.id)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
