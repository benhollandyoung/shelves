import Foundation

/// Index of the transcript line being spoken at `time`: the last timed line whose start is at or before it.
/// Untimed lines never become active. Nil when no timed line has started yet.
func activeLineIndex(in lines: [TranscriptLine], at time: Double) -> Int? {
    var active: Int?
    for (index, line) in lines.enumerated() {
        guard let start = line.start, Double(start) <= time else { continue }
        active = index
    }
    return active
}

/// Seek target for a relative jump, never before the start of the video.
func skippedTime(from current: Double, by delta: Int) -> Int {
    max(0, Int(current.rounded(.down)) + delta)
}

/// Speeds offered in the player, matching the toolbar menu.
let playbackRates: [Double] = [0.5, 0.75, 0.85, 1, 1.25, 1.5, 2]

/// "1x", "1.5x". Written without locale formatting so the decimal point never becomes a comma.
func rateLabel(_ rate: Double) -> String {
    let number = rate == rate.rounded() ? String(Int(rate)) : String(rate)
    return number + "x"
}

/// Play/pause state from the YouTube embed's playerState: 1 is playing, 0 and 2 are not.
/// Other states (buffering, cued, unstarted) return nil so the last known state holds.
func isPlayingState(_ state: Int) -> Bool? {
    switch state {
    case 1: true
    case 0, 2: false
    default: nil
    }
}
