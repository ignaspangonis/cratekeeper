import AppKit
import CratekeeperCore
import Foundation
import Observation
import SwiftUI

enum SidebarItem: String, CaseIterable, Identifiable {
    case deck, duplicates, history, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .deck: return "Deck"
        case .duplicates: return "Duplicates"
        case .history: return "History"
        case .settings: return "Settings"
        }
    }
    var icon: String {
        switch self {
        case .deck: return "rectangle.stack"
        case .duplicates: return "square.on.square"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}

struct Banner: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

enum Verdict {
    case trash, keep, favourite

    var color: Color {
        switch self {
        case .trash: .red
        case .keep: .green
        case .favourite: .yellow
        }
    }

    var icon: String {
        switch self {
        case .trash: "trash.fill"
        case .keep: "checkmark"
        case .favourite: "star.fill"
        }
    }

    var label: String {
        switch self {
        case .trash: "Trashed"
        case .keep: "Kept"
        case .favourite: "Favourite"
        }
    }
}

struct Stamp: Identifiable, Equatable {
    let id = UUID()
    let verdict: Verdict
}

struct Confirmation: Identifiable {
    let id = UUID()
    let title: String
    let lines: [String]
    let actionLabel: String
    var footer = "You can undo this with ⌘Z or from History."
    let action: () -> Void
}

enum Preferences {
    static let lastRoot = "lastRoot"
    static let readOnly = "readOnly"
    static let rekordboxXML = "rekordboxXML"
    static let masterDB = "rekordboxMasterDB"
}

@MainActor
@Observable
final class AppModel {
    var root: URL?
    var readOnly = UserDefaults.standard.bool(forKey: Preferences.readOnly)
    var selection: SidebarItem = .deck
    var mode: RankMode = .combined { didSet { if oldValue != mode { rebuildDeck() } } }
    var deck: [DeckItem] = []
    var folderCards: [FolderCard] = []
    var snapshot: LibrarySnapshot?
    var loading: String?
    var tags: [String: TrackTags] = [:]
    var history: [ActionEntry] = []
    var banner: Banner?
    var stamp: Stamp?
    var confirmation: Confirmation?
    var showLegend = false
    var showFolderSearch = false
    var tagProgress: (done: Int, total: Int)?
    var swipeOffset: CGFloat = 0
    var pinned: [Int: String] = [:]
    var archives: [String] = []
    var excludes: [String] = []
    var favouritesPattern = StateStore.defaultFavouritesPattern
    var busy = false
    let player = PreviewPlayer()

    @ObservationIgnored private(set) var state: StateStore?
    @ObservationIgnored private(set) var actions: LibraryActions?
    @ObservationIgnored private var expandedFolders: Set<String> = []
    @ObservationIgnored private var tagLoads: Set<String> = []

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--read-only") { readOnly = true }
        if let index = arguments.firstIndex(of: "--root"), index + 1 < arguments.count {
            open(URL(fileURLWithPath: (arguments[index + 1] as NSString).expandingTildeInPath))
        } else if let path = UserDefaults.standard.string(forKey: Preferences.lastRoot), FileManager.default.fileExists(atPath: path) {
            open(URL(fileURLWithPath: path))
        }
    }

    var current: DeckItem? { deck.first }

    var currentTrack: TrackCard? {
        if case .track(let card) = current { return card }
        return nil
    }

    var rekordboxXML: URL? {
        get { UserDefaults.standard.string(forKey: Preferences.rekordboxXML).map(URL.init(fileURLWithPath:)) }
        set { UserDefaults.standard.set(newValue?.path, forKey: Preferences.rekordboxXML) }
    }

    var masterDB: URL {
        UserDefaults.standard.string(forKey: Preferences.masterDB).map(URL.init(fileURLWithPath:)) ?? RekordboxReader.defaultMasterDB
    }

    func url(_ relativePath: String) -> URL? { root?.appendingPathComponent(relativePath) }

    func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Use as library"
        panel.message = "Pick the folder that holds your music."
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func setReadOnly(_ value: Bool) {
        readOnly = value
        UserDefaults.standard.set(value, forKey: Preferences.readOnly)
        if let root { open(root) }
    }

    func open(_ url: URL) {
        let url = url.standardizedFileURL
        player.stop()
        do {
            let store = readOnly ? try StateStore.openPreview(root: url) : try StateStore.open(root: url)
            root = url
            state = store
            actions = LibraryActions(root: url, state: store)
            UserDefaults.standard.set(url.path, forKey: Preferences.lastRoot)
            expandedFolders = []
            tags = [:]
            tagLoads = []
            reloadSettings()
            reload()
        } catch {
            show("Could not open \(url.path): \(error)", error: true)
        }
    }

    func reloadSettings() {
        guard let state else { return }
        pinned = state.pinned
        archives = state.archives
        excludes = state.excludes
        favouritesPattern = state.favouritesPattern
        history = state.actions()
    }

    func reload() {
        guard let root, let state else { return }
        let options = state.scanOptions
        let masterDB = masterDB
        let xml = rekordboxXML
        loading = "Reading rekordbox"
        nonisolated(unsafe) let store = state
        Task.detached(priority: .userInitiated) { [weak self] in
            let rekordbox = RekordboxReader.load(masterDB: masterDB, xml: xml)
            let snapshot = LibrarySnapshot.load(
                root: root,
                options: options,
                rekordbox: rekordbox,
                firstSeen: { (try? store.recordFirstSeen($0)) ?? [:] },
                progress: { [weak self] text in Task { @MainActor [weak self] in self?.loading = text } }
            )
            let model = self
            await model?.finishLoad(snapshot, root: root)
        }
    }

    private func finishLoad(_ snapshot: LibrarySnapshot, root: URL) {
        guard self.root == root else { return }
        self.snapshot = snapshot
        loading = nil
        rebuildDeck()
    }

    func rebuildDeck() {
        guard let snapshot, let state else { return }
        let built = Deck.build(cards: snapshot.cards, mode: mode, hidden: state.activeKeeps(), expandedFolders: expandedFolders)
        deck = built.items
        folderCards = built.folderCards
        history = state.actions()
        cardChanged()
    }

    func cardChanged() {
        swipeOffset = 0
        guard let card = currentTrack else {
            player.follow(nil)
            return
        }
        loadTags(card.primary)
        for item in deck.dropFirst().prefix(3) {
            if case .track(let next) = item { loadTags(next.primary) }
        }
        player.follow(url(card.primary.path))
    }

    func loadTags(_ file: AudioFile) {
        guard tags[file.path] == nil, !tagLoads.contains(file.path), let state, let fileURL = url(file.path) else { return }
        if let cached = state.cachedTags(path: file.path, size: file.size, modified: file.modified) {
            tags[file.path] = cached
            return
        }
        tagLoads.insert(file.path)
        Task {
            let read = await TagReader.read(fileURL)
            tags[file.path] = read
            tagLoads.remove(file.path)
            try? state.storeTags(read, path: file.path, size: file.size, modified: file.modified)
        }
    }

    func readAllTags() {
        guard let snapshot, let state, let root, tagProgress == nil else { return }
        let missing = snapshot.cards.map(\.primary).filter { file in
            if tags[file.path] != nil { return false }
            if let cached = state.cachedTags(path: file.path, size: file.size, modified: file.modified) {
                tags[file.path] = cached
                return false
            }
            return true
        }
        guard !missing.isEmpty else { return }
        tagProgress = (0, missing.count)
        Task {
            var done = 0
            for chunk in stride(from: 0, to: missing.count, by: 64).map({ Array(missing[$0..<min($0 + 64, missing.count)]) }) {
                let results = await withTaskGroup(of: (AudioFile, TrackTags).self) { group in
                    for file in chunk {
                        group.addTask { (file, await TagReader.read(root.appendingPathComponent(file.path))) }
                    }
                    return await group.reduce(into: []) { $0.append($1) }
                }
                for (file, read) in results {
                    tags[file.path] = read
                    try? state.storeTags(read, path: file.path, size: file.size, modified: file.modified)
                }
                done += chunk.count
                tagProgress = (done, missing.count)
            }
            tagProgress = nil
        }
    }

    func show(_ text: String, error: Bool = false) {
        let next = Banner(text: text, isError: error)
        banner = next
        Task {
            try? await Task.sleep(for: .seconds(error ? 8 : 4))
            if banner == next { banner = nil }
        }
    }

    func stamp(_ verdict: Verdict) {
        let next = Stamp(verdict: verdict)
        stamp = next
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            if stamp == next { stamp = nil }
        }
    }

    private func guardWritable() -> LibraryActions? {
        if readOnly {
            show("Read-only mode: turn it off in Settings to change files.", error: true)
            return nil
        }
        return actions
    }

    private func perform(_ body: () throws -> Void) {
        do {
            try body()
        } catch {
            show(error.localizedDescription, error: true)
        }
        if let state { history = state.actions() }
    }

    private func dropCurrent(_ id: String) {
        deck.removeAll { $0.id == id }
        cardChanged()
    }

    private func removeFolderFromSnapshot(_ folder: String) {
        guard var snapshot else { return }
        snapshot.cards = snapshot.cards.compactMap { card in
            let remaining = card.files.filter { !$0.path.hasPrefix(folder + "/") }
            guard !remaining.isEmpty else { return nil }
            return remaining.count == card.files.count ? card : card.replacingFiles(remaining)
        }
        self.snapshot = snapshot
    }

    private func replaceCard(_ id: String, with updated: TrackCard?) {
        if var snapshot, let index = snapshot.cards.firstIndex(where: { $0.id == id }) {
            if let updated { snapshot.cards[index] = updated } else { snapshot.cards.remove(at: index) }
            self.snapshot = snapshot
        }
        if let index = deck.firstIndex(where: { $0.id == id }) {
            if let updated { deck[index] = .track(updated) } else { deck.remove(at: index) }
        }
        cardChanged()
    }

    private func addToCard(_ card: TrackCard, file: AudioFile) {
        replaceCard(card.id, with: card.replacingFiles(card.files + [file]))
    }

    func requestTrash(_ card: TrackCard) {
        guard guardWritable() != nil else { return }
        if card.files.count == 1, !card.inRekordbox {
            trash(card, paths: card.paths)
            return
        }
        var lines = card.files.map { "• \($0.folder.isEmpty ? "(library root)" : $0.folder)" }
        if card.inRekordbox { lines.append(rekordboxLine(card)) }
        confirmation = Confirmation(
            title: card.files.count > 1 ? "Move all \(card.files.count) copies to the Trash?" : "Move this rekordbox track to the Trash?",
            lines: lines,
            actionLabel: "Move to Trash"
        ) { [weak self] in self?.trash(card, paths: card.paths) }
    }

    func requestTrashCopy(_ card: TrackCard, file: AudioFile) {
        guard guardWritable() != nil else { return }
        var lines = ["• \(file.path)"]
        if card.rekordboxTrack(file.path, in: snapshot) != nil { lines.append(rekordboxLine(card)) }
        if card.files.count > 1 { lines.append("The other \(card.files.count - 1) cop\(card.files.count == 2 ? "y stays" : "ies stay").") }
        confirmation = Confirmation(title: "Move this copy to the Trash?", lines: lines, actionLabel: "Move to Trash") { [weak self] in
            self?.trash(card, paths: [file.path])
        }
    }

    private func rekordboxLine(_ card: TrackCard) -> String {
        card.plays > 0 ? "In rekordbox · played \(card.plays)×. rekordbox will list it under Missing Files." : "In rekordbox, never played. rekordbox will list it under Missing Files."
    }

    private func trash(_ card: TrackCard, paths: [String]) {
        guard let actions = guardWritable() else { return }
        perform {
            let name = card.primary.name
            try actions.trash(paths, summary: paths.count == card.files.count ? "Trashed \(name)" + (paths.count > 1 ? " (\(paths.count) copies)" : "") : "Trashed one copy of \(name): \(paths.joined(separator: ", "))")
            let remaining = card.files.filter { !paths.contains($0.path) }
            replaceCard(card.id, with: remaining.isEmpty ? nil : card.replacingFiles(remaining))
            stamp(.trash)
            show("Moved to Trash: \(name). ⌘Z to undo.")
        }
    }

    func keep(_ card: TrackCard) {
        guard let actions = guardWritable() else { return }
        perform {
            try actions.keep(card.paths, summary: "Kept \(card.primary.name) for \(LibraryActions.keepMonths) months")
            dropCurrent(card.id)
            stamp(.keep)
            show("Kept \(card.primary.name) until \(Self.monthYear(months: LibraryActions.keepMonths)).")
        }
    }

    func favourite(_ card: TrackCard) {
        guard let actions = guardWritable() else { return }
        perform {
            _ = try actions.favourite(card)
            dropCurrent(card.id)
            stamp(.favourite)
            show("Favourite: cloned into \(state?.favouritesFolder() ?? "favourites") and kept forever.")
        }
    }

    func send(_ card: TrackCard, to folder: String) {
        guard let actions = guardWritable() else { return }
        perform {
            let result = try actions.send(card, toFolder: folder)
            addToCard(card, file: result.clone)
            show("Cloned into \(folder).")
        }
    }

    func sendToPinned(_ slot: Int) {
        guard let card = currentTrack else { return }
        guard let folder = pinned[slot] else {
            show("No folder pinned to \(slot). Pin folders in Settings.", error: true)
            return
        }
        send(card, to: folder)
    }

    func skip() {
        guard !deck.isEmpty else { return }
        deck.append(deck.removeFirst())
        cardChanged()
    }

    func requestTrashFolder(_ folder: FolderCard) {
        guard guardWritable() != nil else { return }
        let played = folder.tracks.filter(\.inRekordbox).count
        var lines = ["• \(folder.path)", "\(folder.tracks.count) tracks · \(Format.bytes(folder.totalSize))"]
        if played > 0 { lines.append("\(played) of them are in rekordbox (none played).") }
        let outside = folder.tracks.flatMap(\.files).filter { !$0.path.hasPrefix(folder.path + "/") }.count
        if outside > 0 { lines.append(outside == 1 ? "1 copy outside this folder stays where it is." : "\(outside) copies outside this folder stay where they are.") }
        confirmation = Confirmation(title: "Move the whole folder to the Trash?", lines: lines, actionLabel: "Move Folder to Trash") { [weak self] in
            self?.trashFolder(folder)
        }
    }

    private func trashFolder(_ folder: FolderCard) {
        guard let actions = guardWritable() else { return }
        perform {
            try actions.trash([folder.path], summary: "Trashed folder \(folder.path) (\(folder.tracks.count) tracks)", kind: .trashFolder)
            removeFolderFromSnapshot(folder.path)
            dropCurrent(folder.id)
            stamp(.trash)
            show("Moved \(folder.path) to Trash. ⌘Z to undo.")
        }
    }

    func keepFolder(_ folder: FolderCard) {
        guard let actions = guardWritable() else { return }
        perform {
            try actions.keep(folder.tracks.flatMap(\.paths), summary: "Kept folder \(folder.path) (\(folder.tracks.count) tracks)", kind: .keepFolder)
            dropCurrent(folder.id)
            stamp(.keep)
            show("Kept \(folder.path) until \(Self.monthYear(months: LibraryActions.keepMonths)).")
        }
    }

    func expandFolder(_ folder: FolderCard) {
        expandedFolders.insert(folder.path)
        guard let index = deck.firstIndex(where: { $0.id == folder.id }) else { return }
        let hidden = state?.activeKeeps() ?? []
        let tracks = folder.tracks.filter { !$0.files.contains { hidden.contains($0.path) } }.map(DeckItem.track)
        deck.replaceSubrange(index...index, with: tracks)
        cardChanged()
    }

    func undoLast() {
        guard let entry = actions?.lastUndoable() else {
            show("Nothing to undo.")
            return
        }
        undo(entry)
    }

    func undo(_ entry: ActionEntry) {
        guard let actions = guardWritable() else { return }
        perform {
            let note = try actions.undo(entry)
            show(note.map { "Undid \"\(entry.summary)\" with notes: \($0)" } ?? "Undid \"\(entry.summary)\".", error: note != nil)
            reload()
        }
    }

    func dedupe(_ duplicate: ExactDuplicate) {
        guard let actions = guardWritable() else { return }
        perform {
            try actions.dedupe(keeper: duplicate.keeper.path, replacing: duplicate.cloneTargets.map(\.path))
            show("Freed \(Format.bytes(duplicate.cloneTargets.reduce(0) { $0 + $1.size })) by cloning \(duplicate.keeper.name).")
        }
    }

    func dedupeAll(_ duplicates: [ExactDuplicate]) {
        guard let actions = guardWritable(), !busy else { return }
        busy = true
        let jobs = duplicates.map { ($0.keeper.path, $0.cloneTargets.map(\.path)) }
        Task {
            var failures = 0
            for (keeper, targets) in jobs {
                do { try actions.dedupe(keeper: keeper, replacing: targets) } catch { failures += 1 }
                await Task.yield()
            }
            busy = false
            history = state?.actions() ?? []
            show(failures == 0 ? "Cloned \(jobs.count) groups." : "Cloned with \(failures) failures; see History.", error: failures > 0)
        }
    }

    func trashExtras(_ duplicate: ExactDuplicate) {
        guard guardWritable() != nil else { return }
        let paths = duplicate.trashSuggestions.map(\.path)
        confirmation = Confirmation(
            title: "Move \(paths.count) extra cop\(paths.count == 1 ? "y" : "ies") to the Trash?",
            lines: paths.map { "• \($0)" } + ["Keeps \(duplicate.keeper.path)"],
            actionLabel: "Move to Trash"
        ) { [weak self] in
            guard let self else { return }
            self.trash(duplicate.card, paths: paths)
        }
    }

    func trashFiles(_ files: [AudioFile], of card: TrackCard) {
        guard guardWritable() != nil else { return }
        confirmation = Confirmation(title: "Move to the Trash?", lines: files.map { "• \($0.path)" }, actionLabel: "Move to Trash") { [weak self] in
            self?.trash(card, paths: files.map(\.path))
        }
    }

    func setPinned(_ slot: Int, _ path: String?) {
        perform { try state?.setPinned(slot: slot, path: path); pinned = state?.pinned ?? [:] }
    }

    func setArchive(_ path: String, _ on: Bool) {
        perform { try state?.setArchive(path, on); archives = state?.archives ?? [] }
        reload()
    }

    func setExcludes(_ patterns: [String]) {
        perform { try state?.setExcludes(patterns); excludes = state?.excludes ?? [] }
        reload()
    }

    func setFavouritesPattern(_ pattern: String) {
        state?.favouritesPattern = pattern.isEmpty ? StateStore.defaultFavouritesPattern : pattern
        favouritesPattern = state?.favouritesPattern ?? pattern
    }

    func pickFolder(message: String) -> String? {
        guard let root else { return nil }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = root
        panel.message = message
        guard panel.runModal() == .OK, let picked = panel.url, let relative = actions?.relativePath(of: picked) else {
            return nil
        }
        return relative
    }

    var allFolders: [String] {
        guard let root else { return [] }
        var result: [String] = []
        let options = state?.scanOptions ?? ScanOptions()
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        while let next = enumerator?.nextObject() as? URL {
            guard (try? next.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                  let relative = actions?.relativePath(of: next) else { continue }
            if options.isExcluded(name: next.lastPathComponent) || options.isArchived(relative) {
                enumerator?.skipDescendants()
                continue
            }
            result.append(relative)
        }
        return result.sorted()
    }

    static func monthYear(months: Int) -> String {
        let date = Calendar.current.date(byAdding: .month, value: months, to: Date())!
        return date.formatted(.dateTime.month(.wide).year())
    }
}

extension TrackCard {
    func replacingFiles(_ files: [AudioFile]) -> TrackCard {
        TrackCard(group: CopyGroup(files: files), oldest: oldest, inRekordbox: inRekordbox, plays: plays, score: score)
    }

    var paths: [String] { files.map(\.path) }

    func rekordboxTrack(_ path: String, in snapshot: LibrarySnapshot?) -> RekordboxTrack? {
        snapshot?.rekordboxTrack(path)
    }
}

enum Format {
    static func groups(_ count: Int) -> String { count == 1 ? "1 group" : "\(count) groups" }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static func date(_ date: Date) -> String {
        date == .distantFuture ? "unknown" : date.formatted(date: .abbreviated, time: .omitted)
    }

    static func kbps(size: Int64, duration: Double) -> String? {
        guard duration > 0 else { return nil }
        return "\(Int((Double(size) * 8 / duration / 1000).rounded())) kbps"
    }
}
