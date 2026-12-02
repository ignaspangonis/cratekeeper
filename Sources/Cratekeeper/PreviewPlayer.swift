import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class PreviewPlayer {
    static let startFraction = 0.3
    static let jumpSeconds = 15.0

    private(set) var url: URL?
    private(set) var isPlaying = false
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var observer: Any?

    init() {
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.position = time.seconds.isFinite ? time.seconds : 0
                if let seconds = self.player.currentItem?.duration.seconds, seconds.isFinite { self.duration = seconds }
            }
        }
    }

    func toggle(_ target: URL) {
        if url == target {
            isPlaying ? pause() : resume()
        } else {
            play(target)
        }
    }

    func play(_ target: URL) {
        url = target
        position = 0
        duration = 0
        let item = AVPlayerItem(url: target)
        player.replaceCurrentItem(with: item)
        isPlaying = true
        Task {
            let length = (try? await item.asset.load(.duration).seconds) ?? 0
            guard url == target, length.isFinite, length > 0 else { return }
            duration = length
            await player.seek(to: CMTime(seconds: length * Self.startFraction, preferredTimescale: 600))
            if isPlaying, url == target { player.play() }
        }
    }

    func follow(_ target: URL?) {
        guard let target else { stop(); return }
        if isPlaying, url != target { play(target) } else if url != target { stop() }
    }

    func resume() {
        isPlaying = true
        player.play()
    }

    func pause() {
        isPlaying = false
        player.pause()
    }

    func stop() {
        pause()
        player.replaceCurrentItem(with: nil)
        url = nil
        position = 0
        duration = 0
    }

    func jump(_ seconds: Double) {
        guard player.currentItem != nil else { return }
        let target = max(0, min(duration, position + seconds))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        position = target
    }
}
