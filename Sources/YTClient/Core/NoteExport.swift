import Foundation

/// The title and channel of a video, as written into an exported note.
struct NoteSource: Equatable {
    var title: String
    var channel: String
}

/// One exported file: a name (ending in .md) and its full contents.
struct NoteFile: Equatable {
    var fileName: String
    var contents: String
}

/// Builds Obsidian-friendly Markdown from a video's note. Pure: no file system or UI access.
enum NoteExport {
    static func watchURL(for videoID: String) -> String {
        "https://www.youtube.com/watch?v=\(videoID)"
    }

    /// A YAML double-quoted scalar. Quotes and backslashes are escaped, and control characters
    /// become escape sequences, so titles with colons, quotes or line breaks stay one value.
    static func yamlString(_ text: String) -> String {
        var out = "\""
        for ch in text {
            switch ch {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n", "\r", "\r\n": out += "\\n"
            case "\t": out += "\\t"
            default:
                if let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1, scalar.value < 0x20 {
                    out += String(format: "\\u%04X", scalar.value)
                } else {
                    out.append(ch)
                }
            }
        }
        return out + "\""
    }

    /// `yyyy-MM-dd` in the calendar's time zone.
    static func dateString(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The whole document: YAML front matter, then the note's own text.
    static func markdown(videoID: String, source: NoteSource, note: String, exportedOn: Date, calendar: Calendar) -> String {
        let front = [
            "---",
            "title: \(yamlString(source.title))",
            "channel: \(yamlString(source.channel))",
            "url: \(yamlString(watchURL(for: videoID)))",
            "exported: \(dateString(exportedOn, calendar: calendar))",
            "---",
            "",
        ].joined(separator: "\n")
        let body = note.hasSuffix("\n") ? note : note + "\n"
        return front + "\n" + body
    }

    private static let illegalCharacters = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)

    /// Replaces illegal characters, collapses whitespace, and trims dots and spaces at the ends.
    private static func clean(_ text: String) -> String {
        let replaced = String(text.map { ch in
            ch.unicodeScalars.contains(where: illegalCharacters.contains) ? " " : ch
        })
        return replaced
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    /// A file name (without extension) that is safe on macOS. Never empty: uses `fallback`, then "Untitled".
    static func safeFileName(_ title: String, fallback: String = "Untitled", maxLength: Int = 120) -> String {
        var name = clean(title)
        if name.count > maxLength {
            name = clean(String(name.prefix(maxLength)))
        }
        if !name.isEmpty { return name }
        let backup = clean(fallback)
        return backup.isEmpty ? "Untitled" : backup
    }

    /// Titles from watch history, keyed by video ID. The latest session with a title wins.
    static func sources(from sessions: [WatchSession]) -> [String: NoteSource] {
        let titled = sessions
            .filter { !$0.title.isEmpty }
            .sorted { $0.startedAt < $1.startedAt }
        return Dictionary(
            titled.map { ($0.videoID, NoteSource(title: $0.title, channel: $0.channel)) },
            uniquingKeysWith: { _, latest in latest }
        )
    }

    /// One file per note that has text. Titles that collide (ignoring case, as macOS does) get the
    /// video ID appended. Any remaining clash gets a counter. Names never repeat.
    static func batch(
        notes: [(videoID: String, note: String)],
        metadata: (String) -> NoteSource?,
        exportedOn: Date,
        calendar: Calendar
    ) -> [NoteFile] {
        let entries = notes.filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let bases = entries.map { safeFileName(metadata($0.videoID)?.title ?? "", fallback: $0.videoID) }

        var counts: [String: Int] = [:]
        for base in bases { counts[base.lowercased(), default: 0] += 1 }

        var used = Set<String>()
        var files: [NoteFile] = []
        for (entry, base) in zip(entries, bases) {
            var stem = (counts[base.lowercased(), default: 0] > 1)
                ? safeFileName("\(base) \(entry.videoID)", fallback: entry.videoID)
                : base
            var counter = 2
            while used.contains(stem.lowercased()) {
                stem = safeFileName("\(base) \(entry.videoID) \(counter)", fallback: entry.videoID)
                counter += 1
            }
            used.insert(stem.lowercased())

            let source = metadata(entry.videoID) ?? NoteSource(title: entry.videoID, channel: "")
            files.append(NoteFile(
                fileName: stem + ".md",
                contents: markdown(videoID: entry.videoID, source: source, note: entry.note,
                                   exportedOn: exportedOn, calendar: calendar)
            ))
        }
        return files
    }
}
