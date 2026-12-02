import CratekeeperCore
import Foundation
import Observation

enum Preferences {
    static let lastRoot = "lastRoot"
    static let readOnly = "readOnly"
    static let rekordboxXML = "rekordboxXML"
    static let masterDB = "rekordboxMasterDB"
}

@MainActor
@Observable
final class LibraryModel {
    var root: URL?
    var readOnly: Bool
    var deck: DeckState?
    var loading: String?
    var history: [ActionEntry] = []

    let feedback: Feedback
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private(set) var state: StateStore?
    @ObservationIgnored private(set) var actions: LibraryActions?
    @ObservationIgnored private(set) var loadTask: Task<Void, Never>?

    init(feedback: Feedback, defaults: UserDefaults = .standard) {
        self.feedback = feedback
        self.defaults = defaults
        readOnly = defaults.bool(forKey: Preferences.readOnly)
    }

    var snapshot: LibrarySnapshot? { deck?.snapshot }

    var rekordboxXML: URL? {
        get { defaults.string(forKey: Preferences.rekordboxXML).map(URL.init(fileURLWithPath:)) }
        set { defaults.set(newValue?.path, forKey: Preferences.rekordboxXML) }
    }

    var masterDB: URL {
        defaults.string(forKey: Preferences.masterDB).map(URL.init(fileURLWithPath:)) ?? RekordboxReader.defaultMasterDB
    }

    var lastRoot: URL? {
        guard let path = defaults.string(forKey: Preferences.lastRoot), FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    func url(_ relativePath: String) -> URL? { root?.appendingPathComponent(relativePath) }

    func open(_ url: URL) -> Bool {
        let url = url.standardizedFileURL
        do {
            let store = readOnly ? try StateStore.openPreview(root: url) : try StateStore.open(root: url)
            root = url
            state = store
            actions = LibraryActions(root: url, state: store)
            deck = nil
            defaults.set(url.path, forKey: Preferences.lastRoot)
            reload()
            return true
        } catch {
            feedback.show("Could not open \(url.path): \(error)", error: true)
            return false
        }
    }

    func reload() {
        guard let root, let state else { return }
        let options = state.scanOptions
        let masterDB = masterDB
        let xml = rekordboxXML
        loading = "Reading rekordbox"
        nonisolated(unsafe) let store = state
        loadTask = Task { [weak self] in
            let snapshot = await Task.detached(priority: .userInitiated) { [weak self] in
                LibrarySnapshot.load(
                    root: root,
                    options: options,
                    rekordbox: RekordboxReader.load(masterDB: masterDB, xml: xml),
                    firstSeen: { (try? store.recordFirstSeen($0)) ?? [:] },
                    progress: { text in Task { @MainActor [weak self] in self?.loading = text } }
                )
            }.value
            self?.finishLoad(snapshot, root: root)
        }
    }

    private func finishLoad(_ snapshot: LibrarySnapshot, root: URL) {
        guard self.root == root, let state else { return }
        deck = DeckState(snapshot: snapshot, mode: deck?.mode ?? .combined, hidden: state.activeKeeps(), expandedFolders: deck?.expandedFolders ?? [])
        loading = nil
        history = state.actions()
    }

    func rebuildDeck(mode: RankMode? = nil) {
        guard let state else { return }
        deck?.rebuild(mode: mode, hidden: state.activeKeeps())
    }

    var hidden: Set<String> { state?.activeKeeps() ?? [] }

    func writable() -> LibraryActions? {
        if readOnly {
            feedback.show("Read-only mode: turn it off in Settings to change files.", error: true)
            return nil
        }
        return actions
    }

    func perform(_ body: () throws -> Void) {
        do {
            try body()
        } catch {
            feedback.show(error.localizedDescription, error: true)
        }
        refreshHistory()
    }

    func refreshHistory() {
        history = state?.actions() ?? []
    }

    func trash(_ card: TrackCard, paths: [String]) {
        guard let actions = writable() else { return }
        perform {
            let name = card.primary.name
            let summary = paths.count == card.files.count
                ? "Trashed \(name)" + (paths.count > 1 ? " (\(paths.count) copies)" : "")
                : "Trashed one copy of \(name): \(paths.joined(separator: ", "))"
            try actions.trash(paths, summary: summary)
            deck?.removeFiles(Set(paths), from: card.id)
            feedback.stamp(.trash)
            feedback.show("Moved to Trash: \(name). ⌘Z to undo.")
        }
    }

    func requestTrash(_ card: TrackCard, paths: [String], title: String, lines: [String]) {
        guard writable() != nil else { return }
        feedback.confirmation = Confirmation(title: title, lines: lines, actionLabel: "Move to Trash") { [weak self] in
            self?.trash(card, paths: paths)
        }
    }

    func undoLast() {
        guard let entry = actions?.lastUndoable() else {
            feedback.show("Nothing to undo.")
            return
        }
        undo(entry)
    }

    func undo(_ entry: ActionEntry) {
        guard let actions = writable() else { return }
        perform {
            let note = try actions.undo(entry)
            feedback.show(note.map { "Undid \"\(entry.summary)\" with notes: \($0)" } ?? "Undid \"\(entry.summary)\".", error: note != nil)
            reload()
        }
    }
}
