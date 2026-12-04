import Foundation
import Observation

/// One line of a transcript. `start` is nil when the pasted text had no timestamp.
struct TranscriptLine: Codable, Hashable {
    var start: Int?
    var text: String
}

/// Turns a transcript copied from YouTube's "Show transcript" panel into timed lines.
/// Accepts "0:05" on one line with the text below, "1:02:03 text" on one line, or plain text.
enum TranscriptParser {
    static func parseTimestamp(_ s: String) -> Int? {
        let parts = s.split(separator: ":", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard parts.count == s.split(separator: ":").count, (2...3).contains(parts.count) else { return nil }
        if parts.count == 2 {
            guard parts[1] < 60 else { return nil }
            return parts[0] * 60 + parts[1]
        }
        guard parts[1] < 60, parts[2] < 60 else { return nil }
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    }

    /// One piece of YouTube's accessibility label: "13 seconds", "1 minute,", "2 hours,".
    private static let labelPart = #"\d+ ?(?:hours?|minutes?|seconds?)(?:, ?)?"#
    /// A timestamp run together with its label, then the text: `1:291 minute, 29 secondsSi vous…`.
    /// Timestamps are always m:ss with two digits for the seconds, so the split is unambiguous.
    private static let stampWithLabel = try! Regex(#"^(\d{1,2}(?::\d{2}){1,2})(?:"# + labelPart + #")+(.*)$"#)
    /// A label on its own, or glued to the text that follows it.
    private static let labelOnly = try! Regex(#"^(?:"# + labelPart + #")+(.*)$"#)

    private enum Classified {
        case stamp(Int)              // a timestamp with no text on its line
        case timed(Int, String)      // a timestamp and its text on one line
        case text(String)            // plain text, untimed
        case drop                    // nothing useful: an empty label
    }

    private static func classify(_ line: String) -> Classified {
        if line == "LIVE" { return .stamp(0) }
        if let m = line.wholeMatch(of: stampWithLabel), let start = parseTimestamp(String(m.output[1].substring ?? "")) {
            let rest = String(m.output[2].substring ?? "").trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? .stamp(start) : .timed(start, rest)
        }
        if let m = line.wholeMatch(of: labelOnly) {
            let rest = String(m.output[1].substring ?? "").trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? .drop : .text(rest)
        }
        if let stamp = leadingTimestamp(line) {
            return stamp.rest.isEmpty ? .stamp(stamp.start) : .timed(stamp.start, stamp.rest)
        }
        // A bare label glued to the text: "secondsSalut…".
        if line.hasPrefix("seconds"), line.count > 7 {
            let rest = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return .text(rest) }
        }
        return .text(line)
    }

    /// A line that starts with a valid timestamp, with whatever text follows it.
    private static func leadingTimestamp(_ line: String) -> (start: Int, rest: String)? {
        let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard let first = parts.first, first.contains(":"),
              let start = parseTimestamp(String(first)) else { return nil }
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespaces) : ""
        return (start, rest)
    }

    static func parse(_ raw: String) -> [TranscriptLine] {
        let items = raw
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map(classify)
            .filter { if case .drop = $0 { false } else { true } }

        var out: [TranscriptLine] = []
        var i = 0
        while i < items.count {
            switch items[i] {
            case .timed(let start, let text):
                out.append(TranscriptLine(start: start, text: text))
                i += 1
            case .text(let text):
                out.append(TranscriptLine(start: nil, text: text))
                i += 1
            case .stamp(let start):
                // A timestamp takes the text on the next line. A timestamp with nothing after it is dropped.
                if i + 1 < items.count, case .text(let text) = items[i + 1] {
                    out.append(TranscriptLine(start: start, text: text))
                    i += 2
                } else {
                    i += 1
                }
            case .drop:
                i += 1
            }
        }
        return out
    }
}

/// Notes (Markdown) and transcripts, keyed by video ID.
struct Annotations: Codable, Equatable {
    var notes: [String: String] = [:]
    var transcripts: [String: [TranscriptLine]] = [:]
}

@Observable
final class AnnotationStore {
    private(set) var data: Annotations
    private let store: JSONStore<Annotations>

    init(url: URL) {
        store = JSONStore(url: url)
        data = (try? store.load()) ?? Annotations()
    }

    func note(for videoID: String) -> String {
        data.notes[videoID] ?? ""
    }

    func setNote(_ text: String, for videoID: String) {
        if text.isEmpty {
            data.notes[videoID] = nil
        } else {
            data.notes[videoID] = text
        }
        persist()
    }

    func transcript(for videoID: String) -> [TranscriptLine] {
        data.transcripts[videoID] ?? []
    }

    /// Parses and stores a pasted transcript. Returns how many lines were understood. Nothing is stored if zero.
    @discardableResult
    func setTranscript(raw: String, for videoID: String) -> Int {
        let lines = TranscriptParser.parse(raw)
        guard !lines.isEmpty else { return 0 }
        data.transcripts[videoID] = lines
        persist()
        return lines.count
    }

    func removeTranscript(for videoID: String) {
        data.transcripts[videoID] = nil
        persist()
    }

    private func persist() {
        try? store.save(data)
    }
}
