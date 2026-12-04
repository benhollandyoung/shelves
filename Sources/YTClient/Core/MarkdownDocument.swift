import Foundation

/// One editable block of a note: its raw Markdown, and how many blank lines follow it.
struct MarkdownChunk: Equatable {
    var raw: String
    var blanksAfter: Int
}

/// A note split into blocks that can be rendered and edited one at a time.
/// `text()` joins them back exactly, so untouched blocks keep their original spacing.
struct MarkdownDocument: Equatable {
    var leadingBlanks: Int
    var chunks: [MarkdownChunk]

    static func parse(_ text: String) -> MarkdownDocument {
        var leading = 0
        var chunks: [MarkdownChunk] = []
        var raw: [String] = []
        var inFence = false

        func flush() {
            guard !raw.isEmpty else { return }
            chunks.append(MarkdownChunk(raw: raw.joined(separator: "\n"), blanksAfter: 0))
            raw = []
        }

        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !inFence && trimmed.isEmpty {
                if raw.isEmpty {
                    if chunks.isEmpty {
                        leading += 1
                    } else {
                        chunks[chunks.count - 1].blanksAfter += 1
                    }
                } else {
                    flush()
                    chunks[chunks.count - 1].blanksAfter += 1
                }
                continue
            }
            if trimmed.hasPrefix("```") { inFence.toggle() }
            raw.append(line)
        }
        flush()
        return MarkdownDocument(leadingBlanks: leading, chunks: chunks)
    }

    func text() -> String {
        var lines = Array(repeating: "", count: leadingBlanks)
        for chunk in chunks {
            lines += chunk.raw.components(separatedBy: "\n")
            lines += Array(repeating: "", count: chunk.blanksAfter)
        }
        return lines.joined(separator: "\n")
    }

    /// Replaces one block's raw Markdown. A block left empty is removed, and its spacing is kept.
    mutating func setRaw(_ raw: String, at index: Int) {
        guard chunks.indices.contains(index) else { return }
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let removed = chunks.remove(at: index)
            if index == 0 {
                leadingBlanks += removed.blanksAfter
            } else {
                chunks[index - 1].blanksAfter += removed.blanksAfter
            }
        } else {
            chunks[index].raw = raw
        }
    }

    /// Adds an empty block at the end and returns its index, ready to be edited.
    @discardableResult
    mutating func appendBlock() -> Int {
        if !chunks.isEmpty {
            chunks[chunks.count - 1].blanksAfter = max(1, chunks[chunks.count - 1].blanksAfter)
        }
        chunks.append(MarkdownChunk(raw: "", blanksAfter: 0))
        return chunks.count - 1
    }
}
