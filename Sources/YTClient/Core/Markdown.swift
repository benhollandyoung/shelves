import Foundation
import AppKit

enum MDListMarker: Equatable {
    case bullet
    case number(Int)
}

struct MDListItem: Equatable {
    var depth: Int
    var marker: MDListMarker
    var checked: Bool?
    var text: String
}

/// A block-level piece of a Markdown document.
enum MDBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case list([MDListItem])
    case quote([String])
    case callout(kind: String, title: String, lines: [String])
    case code(language: String?, text: String)
    case table(header: [String], rows: [[String]])
    case rule
}

/// Block parser for the Markdown Obsidian uses. Covers headings, paragraphs, nested and task lists,
/// quotes, callouts, fenced code, tables and rules.
enum MarkdownParser {
    static func parse(_ source: String) -> [MDBlock] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [MDBlock] = []
        var paragraph: [String] = []

        func flush() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: "\n")))
                paragraph = []
            }
        }

        var i = 0
        while i < lines.count {
            let raw = lines[i]
            let t = raw.trimmingCharacters(in: .whitespaces)

            if t.hasPrefix("```") {
                flush()
                let language = String(t.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[i])
                    i += 1
                }
                i += 1 // The closing fence, or the end of the input.
                blocks.append(.code(language: language.isEmpty ? nil : language, text: code.joined(separator: "\n")))
                continue
            }

            if t.isEmpty {
                flush()
                i += 1
                continue
            }

            if isRule(t) {
                flush()
                blocks.append(.rule)
                i += 1
                continue
            }

            if let h = heading(t) {
                flush()
                blocks.append(.heading(level: h.level, text: h.text))
                i += 1
                continue
            }

            if t.hasPrefix(">") {
                flush()
                var quoted: [String] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    var content = lines[i].trimmingCharacters(in: .whitespaces).dropFirst()
                    if content.first == " " { content = content.dropFirst() }
                    quoted.append(String(content))
                    i += 1
                }
                blocks.append(callout(from: quoted) ?? .quote(quoted))
                continue
            }

            if t.hasPrefix("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                flush()
                let header = cells(t)
                i += 2
                var rows: [[String]] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(cells(lines[i].trimmingCharacters(in: .whitespaces)))
                    i += 1
                }
                blocks.append(.table(header: header, rows: rows))
                continue
            }

            if item(raw) != nil {
                flush()
                // A list ends when the marker changes from bullet to number or back, as in Obsidian.
                var items: [MDListItem] = []
                let kind = item(raw)?.marker
                while i < lines.count, let next = item(lines[i]), sameKind(next.marker, kind) {
                    items.append(next)
                    i += 1
                }
                blocks.append(.list(items))
                continue
            }

            paragraph.append(t)
            i += 1
        }
        flush()
        return blocks
    }

    static func sameKind(_ a: MDListMarker, _ b: MDListMarker?) -> Bool {
        switch (a, b) {
        case (.bullet, .bullet?): true
        case (.number, .number?): true
        default: false
        }
    }

    static func heading(_ t: String) -> (level: Int, text: String)? {
        let hashes = t.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = t.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        return (hashes, rest.trimmingCharacters(in: .whitespaces))
    }

    static func isRule(_ t: String) -> Bool {
        let stripped = t.filter { !$0.isWhitespace }
        guard stripped.count >= 3, let c = stripped.first, "-*_".contains(c) else { return false }
        return stripped.allSatisfy { $0 == c }
    }

    static func isTableSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.contains("|"), t.contains("-") else { return false }
        return cells(t).allSatisfy { cell in
            !cell.isEmpty && cell.contains("-") && cell.allSatisfy { $0 == "-" || $0 == ":" }
        }
    }

    static func cells(_ t: String) -> [String] {
        var s = Substring(t)
        if s.hasPrefix("|") { s = s.dropFirst() }
        if s.hasSuffix("|") { s = s.dropLast() }
        return s.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// `[!kind] Optional title` on the first quoted line turns the quote into a callout.
    static func callout(from lines: [String]) -> MDBlock? {
        guard let first = lines.first, first.hasPrefix("[!"),
              let close = first.firstIndex(of: "]") else { return nil }
        let kindStart = first.index(first.startIndex, offsetBy: 2)
        guard kindStart < close else { return nil }
        let kind = String(first[kindStart..<close]).lowercased()
        let rest = first[first.index(after: close)...].trimmingCharacters(in: .whitespaces)
        let title = rest.isEmpty ? kind.capitalized : rest
        return .callout(kind: kind, title: title, lines: Array(lines.dropFirst()))
    }

    /// One list line: indentation gives depth, the marker gives bullet or number, `[ ]`/`[x]` gives a task.
    static func item(_ raw: String) -> MDListItem? {
        let indent = raw.prefix { $0 == " " || $0 == "\t" }
        let depth = indent.count / 2
        let rest = raw.dropFirst(indent.count)

        let marker: MDListMarker
        let body: Substring
        if let first = rest.first, "-*+".contains(first), rest.dropFirst().first == " " {
            marker = .bullet
            body = rest.dropFirst(2)
        } else {
            let digits = rest.prefix { $0.isNumber }
            guard !digits.isEmpty, let n = Int(digits), rest.dropFirst(digits.count).hasPrefix(". ") else { return nil }
            marker = .number(n)
            body = rest.dropFirst(digits.count + 2)
        }

        var text = String(body)
        var checked: Bool?
        if text.hasPrefix("[ ] ") {
            checked = false
            text = String(text.dropFirst(4))
        } else if text.hasPrefix("[x] ") || text.hasPrefix("[X] ") {
            checked = true
            text = String(text.dropFirst(4))
        }
        return MDListItem(depth: depth, marker: marker, checked: checked, text: text.trimmingCharacters(in: .whitespaces))
    }
}

/// Inline Markdown plus Obsidian's own syntax: [[wikilinks]], #tags and ==highlights==.
enum MarkdownInline {
    static let highlightColor = NSColor.systemYellow.withAlphaComponent(0.35)

    static func attributed(_ text: String) -> AttributedString {
        var result = AttributedString()
        // Highlights are split first, so each run can be given a background.
        for (index, part) in text.components(separatedBy: "==").enumerated() {
            guard !part.isEmpty else { continue }
            var segment = parse(linkify(part))
            if index % 2 == 1 {
                segment[AttributeScopes.AppKitAttributes.BackgroundColorAttribute.self] = highlightColor
            }
            result += segment
        }
        return result
    }

    private static func parse(_ s: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: s, options: options)) ?? AttributedString(s)
    }

    /// Rewrites wikilinks and tags as Markdown links so they survive parsing. Code spans are left alone.
    static func linkify(_ s: String) -> String {
        var out = ""
        var i = s.startIndex
        var inCode = false
        while i < s.endIndex {
            let c = s[i]
            if c == "`" {
                inCode.toggle()
                out.append(c)
                i = s.index(after: i)
                continue
            }
            if !inCode, s[i...].hasPrefix("[["), let close = s[i...].range(of: "]]") {
                let inner = s[s.index(i, offsetBy: 2)..<close.lowerBound]
                let parts = inner.split(separator: "|", maxSplits: 1)
                if let first = parts.first {
                    let target = String(first).trimmingCharacters(in: .whitespaces)
                    let alias = parts.count > 1 ? String(parts[1]) : target
                    let encoded = target.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? target
                    out += "[\(alias)](obsidian-link://\(encoded))"
                    i = close.upperBound
                    continue
                }
            }
            if !inCode, c == "#", i == s.startIndex || s[s.index(before: i)].isWhitespace {
                let start = s.index(after: i)
                if start < s.endIndex, s[start].isLetter {
                    var end = start
                    while end < s.endIndex, s[end].isLetter || s[end].isNumber || "-_/".contains(s[end]) {
                        end = s.index(after: end)
                    }
                    let tag = String(s[start..<end])
                    out += "[#\(tag)](obsidian-tag://\(tag))"
                    i = end
                    continue
                }
            }
            out.append(c)
            i = s.index(after: i)
        }
        return out
    }
}
