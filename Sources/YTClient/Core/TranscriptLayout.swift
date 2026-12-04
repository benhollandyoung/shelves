import Foundation

/// The transcript as one block of text, with each line's position recorded. Lets the UI map a
/// selection back to the lines it covers, and a click on a timestamp back to its second.
struct TranscriptLayout {
    let lines: [TranscriptLine]
    /// The rendered text: "0:05  words…" per timed line, "words…" per untimed line.
    private(set) var string = ""
    /// Each line's full range in `string`, including its newline.
    private(set) var lineRanges: [NSRange] = []
    /// Each timed line's timestamp range, the only part that seeks.
    private(set) var timeRanges: [NSRange?] = []

    init(lines: [TranscriptLine]) {
        self.lines = lines
        let out = NSMutableString()
        for line in lines {
            let start = out.length
            var timeRange: NSRange?
            if let seconds = line.start {
                let label = Self.clock(seconds)
                timeRange = NSRange(location: out.length, length: (label as NSString).length)
                out.append(label + "  ")
            }
            out.append(line.text + "\n")
            lineRanges.append(NSRange(location: start, length: out.length - start))
            timeRanges.append(timeRange)
        }
        string = out as String
    }

    /// The line containing a character, if any.
    func lineIndex(at location: Int) -> Int? {
        lineRanges.firstIndex { NSLocationInRange(location, $0) }
    }

    /// Every line a range touches, in order.
    func lineIndices(in range: NSRange) -> [Int] {
        lineRanges.indices.filter { NSIntersectionRange(range, lineRanges[$0]).length > 0 }
    }

    /// The second to seek to, when the character is part of a timestamp.
    func seekTarget(at location: Int) -> Int? {
        for (i, range) in timeRanges.enumerated() {
            if let range, NSLocationInRange(location, range) { return lines[i].start }
        }
        return nil
    }

    /// m:ss, or h:mm:ss from an hour. Zero reads as 0:00.
    static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
