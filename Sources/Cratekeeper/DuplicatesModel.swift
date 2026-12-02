import CratekeeperCore
import Foundation
import Observation

@MainActor
@Observable
final class DuplicatesModel {
    var busy = false

    @ObservationIgnored private let library: LibraryModel
    private var feedback: Feedback { library.feedback }

    init(library: LibraryModel) {
        self.library = library
    }

    var exact: [ExactDuplicate] {
        guard let snapshot = library.snapshot, let state = library.state else { return [] }
        return Duplicates.exact(snapshot.cards, cloneLinks: state.cloneLinks) { snapshot.rekordboxTrack($0) }
    }

    func near(tags: [String: TrackTags]) -> [NearDuplicate] {
        guard let snapshot = library.snapshot else { return [] }
        return Duplicates.near(snapshot.cards, tags: tags) { snapshot.rekordboxTrack($0) }
    }

    func dedupe(_ duplicate: ExactDuplicate) {
        guard let actions = library.writable() else { return }
        library.perform {
            try actions.dedupe(keeper: duplicate.keeper.path, replacing: duplicate.cloneTargets.map(\.path))
            feedback.show("Freed \(Format.bytes(duplicate.cloneTargets.reduce(0) { $0 + $1.size })) by cloning \(duplicate.keeper.name).")
        }
    }

    func requestDedupeAll(_ duplicates: [ExactDuplicate], savings: Int64) {
        feedback.confirmation = Confirmation(
            title: "Turn \(Format.groups(duplicates.count)) into APFS clones?",
            lines: ["Every file stays at its path with its dates and tags; the copies share disk blocks.", "Each copy is byte-compared first. Frees about \(Format.bytes(savings))."],
            actionLabel: "Clone All",
            footer: "Clones stay as normal files, so this has no undo. It only changes how the files are stored on disk."
        ) { [weak self] in self?.dedupeAll(duplicates) }
    }

    private func dedupeAll(_ duplicates: [ExactDuplicate]) {
        guard let actions = library.writable(), !busy else { return }
        busy = true
        let jobs = duplicates.map { ($0.keeper.path, $0.cloneTargets.map(\.path)) }
        Task {
            var failures = 0
            for (keeper, targets) in jobs {
                do { try actions.dedupe(keeper: keeper, replacing: targets) } catch { failures += 1 }
                await Task.yield()
            }
            busy = false
            library.refreshHistory()
            feedback.show(failures == 0 ? "Cloned \(jobs.count) groups." : "Cloned with \(failures) failures; see History.", error: failures > 0)
        }
    }

    func requestTrashExtras(_ duplicate: ExactDuplicate) {
        let paths = duplicate.trashSuggestions.map(\.path)
        library.requestTrash(
            duplicate.card,
            paths: paths,
            title: "Move \(paths.count) extra cop\(paths.count == 1 ? "y" : "ies") to the Trash?",
            lines: paths.map { "• \($0)" } + ["Keeps \(duplicate.keeper.path)"]
        )
    }

    func requestTrash(_ files: [AudioFile], of card: TrackCard) {
        library.requestTrash(card, paths: files.map(\.path), title: "Move to the Trash?", lines: files.map { "• \($0.path)" })
    }
}
