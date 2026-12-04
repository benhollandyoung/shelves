import Foundation
import Observation

/// Where to start a video. Nil means from the beginning.
/// Positions under 10 seconds aren't worth resuming. Anything within the last 30 seconds counts as finished.
func resumePoint(saved: Double?, duration: Int) -> Int? {
    guard let saved, saved >= 10 else { return nil }
    if duration > 0, saved >= Double(duration - 30) { return nil }
    return Int(saved)
}

/// Last known playback position per video.
@Observable
final class PlaybackStore {
    private(set) var positions: [String: Double]
    private let store: JSONStore<[String: Double]>
    /// What is on disk. Writes are throttled so a playing video doesn't rewrite the file every tick.
    private var persisted: [String: Double]

    init(url: URL) {
        let loaded = (try? JSONStore<[String: Double]>(url: url).load()) ?? [:]
        store = JSONStore(url: url)
        positions = loaded
        persisted = loaded
    }

    func position(for videoID: String) -> Double? {
        positions[videoID]
    }

    /// Remembers where playback is. Near the end, or at zero, the saved position is dropped instead.
    func record(videoID: String, seconds: Double, duration: Int) {
        if seconds < 1 || (duration > 0 && seconds >= Double(duration - 30)) {
            clear(videoID)
            return
        }
        positions[videoID] = seconds
        if let last = persisted[videoID], abs(seconds - last) < 5 { return }
        persist()
    }

    func clear(_ videoID: String) {
        guard positions[videoID] != nil else { return }
        positions[videoID] = nil
        persist()
    }

    /// Writes any positions that were held back by the throttle. Call when a player closes.
    func flush() {
        persist()
    }

    private func persist() {
        try? store.save(positions)
        persisted = positions
    }
}
