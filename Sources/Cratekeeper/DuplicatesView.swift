import CratekeeperCore
import SwiftUI

struct DuplicatesView: View {
    @Environment(AppModel.self) private var model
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
    @Environment(AppModel.self) private var model

    var body: some View {
        let duplicates = computed
        let sameFolder = duplicates.filter(\.isSameFolder)
        let crossFolder = duplicates.filter { !$0.cloneTargets.isEmpty }
        let cloneSavings = crossFolder.reduce(Int64(0)) { $0 + $1.cloneTargets.reduce(0) { $0 + $1.size } }
        List {
            Section {
                ForEach(sameFolder) { duplicate in
                    DuplicateRow(duplicate: duplicate, files: duplicate.trashSuggestions, verb: "Trash extras") {
                        model.trashExtras(duplicate)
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
                        model.confirmation = Confirmation(
                            title: "Turn \(Format.groups(crossFolder.count)) into APFS clones?",
                            lines: ["Every file stays at its path with its dates and tags; the copies share disk blocks.", "Each copy is byte-compared first. Frees about \(Format.bytes(cloneSavings))."],
                            actionLabel: "Clone All",
                            footer: "Clones stay as normal files, so this has no undo. It only changes how the files are stored on disk."
                        ) { model.dedupeAll(crossFolder) }
                    }
                    .disabled(model.readOnly || model.busy || crossFolder.isEmpty)
                }
            }
        }
    }

    private var computed: [ExactDuplicate] {
        guard let snapshot = model.snapshot, let state = model.state else { return [] }
        return Duplicates.exact(snapshot.cards, cloneLinks: state.cloneLinks) { snapshot.rekordboxTrack($0) }
    }
}

private struct DuplicateRow: View {
    @Environment(AppModel.self) private var model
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
            Button(verb, action: action).disabled(model.readOnly || model.busy)
        }
        .padding(.vertical, 3)
    }
}

private struct NearDuplicatesList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let progress = model.tagProgress {
            VStack(alignment: .leading) {
                ProgressView(value: Double(progress.done), total: Double(progress.total))
                Text("Reading tags \(progress.done) of \(progress.total)").foregroundStyle(.secondary)
            }
        } else if let snapshot = model.snapshot, tagsReady(snapshot) {
            let groups = Duplicates.near(snapshot.cards, tags: model.tags) { snapshot.rekordboxTrack($0) }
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
                Button("Read tags") { model.readAllTags() }
            }
        }
    }

    private func tagsReady(_ snapshot: LibrarySnapshot) -> Bool {
        snapshot.cards.allSatisfy { model.tags[$0.primary.path] != nil }
    }
}

private struct NearRow: View {
    @Environment(AppModel.self) private var model
    let group: NearDuplicate

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(group.cards) { card in
                let tags = model.tags[card.primary.path]
                HStack {
                    Image(systemName: group.suggestedKeeper == card.id ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(group.suggestedKeeper == card.id ? .green : .secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(tags?.artist ?? "") – \(tags?.title ?? card.primary.name)").lineLimit(1)
                        Text(card.primary.path).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    RekordboxBadge(card: card)
                    Text([card.primary.fileExtension.uppercased(), tags.flatMap { Format.kbps(size: card.primary.size, duration: $0.duration) }, tags.map { Duration.seconds($0.duration).formatted(.time(pattern: .minuteSecond)) }].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    Button("Trash") { model.trashFiles(card.files, of: card) }
                        .disabled(model.readOnly || group.suggestedKeeper == card.id)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
