import AppKit
import CratekeeperCore
import Foundation
import Observation

@MainActor
@Observable
final class SettingsModel {
    var pinned: [Int: String] = [:]
    var archives: [String] = []
    var excludes: [String] = []
    var favouritesPattern = StateStore.defaultFavouritesPattern

    @ObservationIgnored private let library: LibraryModel

    init(library: LibraryModel) {
        self.library = library
    }

    func refresh() {
        guard let state = library.state else { return }
        pinned = state.pinned
        archives = state.archives
        excludes = state.excludes
        favouritesPattern = state.favouritesPattern
    }

    func setPinned(_ slot: Int, _ path: String?) {
        library.perform { try library.state?.setPinned(slot: slot, path: path) }
        refresh()
    }

    func setArchive(_ path: String, _ on: Bool) {
        library.perform { try library.state?.setArchive(path, on) }
        refresh()
        library.reload()
    }

    func setExcludes(_ patterns: [String]) {
        library.perform { try library.state?.setExcludes(patterns) }
        refresh()
        library.reload()
    }

    func setFavouritesPattern(_ pattern: String) {
        library.state?.favouritesPattern = pattern.isEmpty ? StateStore.defaultFavouritesPattern : pattern
        refresh()
    }

    func setRekordboxXML(_ url: URL?) {
        library.rekordboxXML = url
        library.reload()
    }

    func pickFolder(message: String) -> String? {
        guard let root = library.root else { return nil }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = root
        panel.message = message
        guard panel.runModal() == .OK, let picked = panel.url else { return nil }
        return library.actions?.relativePath(of: picked)
    }

    var allFolders: [String] {
        guard let root = library.root, let actions = library.actions else { return [] }
        let options = library.state?.scanOptions ?? ScanOptions()
        var result: [String] = []
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        while let next = enumerator?.nextObject() as? URL {
            guard (try? next.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                  let relative = actions.relativePath(of: next) else { continue }
            if options.isExcluded(name: next.lastPathComponent) || options.isArchived(relative) {
                enumerator?.skipDescendants()
                continue
            }
            result.append(relative)
        }
        return result.sorted()
    }
}
