import CratekeeperCore
import Foundation
import Observation

@MainActor
@Observable
final class TagModel {
    var tags: [String: TrackTags] = [:]
    var progress: (done: Int, total: Int)?

    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private var loads: Set<String> = []

    init(library: LibraryModel) {
        self.library = library
    }

    func reset() {
        tags = [:]
        loads = []
    }

    func load(_ file: AudioFile) {
        guard tags[file.path] == nil, !loads.contains(file.path), let state = library.state, let url = library.url(file.path) else { return }
        if let cached = state.cachedTags(path: file.path, size: file.size, modified: file.modified) {
            tags[file.path] = cached
            return
        }
        loads.insert(file.path)
        Task {
            let read = await TagReader.read(url)
            tags[file.path] = read
            loads.remove(file.path)
            try? state.storeTags(read, path: file.path, size: file.size, modified: file.modified)
        }
    }

    func isReady(for cards: [TrackCard]) -> Bool {
        cards.allSatisfy { tags[$0.primary.path] != nil }
    }

    func readAll() {
        guard let cards = library.deck?.cards, let state = library.state, let root = library.root, progress == nil else { return }
        let missing = cards.map(\.primary).filter { file in
            if tags[file.path] != nil { return false }
            if let cached = state.cachedTags(path: file.path, size: file.size, modified: file.modified) {
                tags[file.path] = cached
                return false
            }
            return true
        }
        guard !missing.isEmpty else { return }
        progress = (0, missing.count)
        Task {
            var done = 0
            for start in stride(from: 0, to: missing.count, by: 64) {
                let chunk = missing[start..<min(start + 64, missing.count)]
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
                progress = (done, missing.count)
            }
            progress = nil
        }
    }
}
