import Foundation

/// An article's paragraphs as one block of text, so a text view can show the whole article and a
/// selection can be mapped back to the paragraph it sits in. A segment that starts with '#' is a
/// heading: its markers are dropped here and the level is kept.
struct ArticleLayout: Equatable {
    struct Paragraph: Equatable {
        /// The paragraph's text, without heading markers.
        let text: String
        /// 0 for body text, otherwise the heading level (1 for '#').
        let heading: Int
        /// Where the text sits in `string` in UTF-16 units. The newline after it is not included.
        let range: NSRange
    }

    private(set) var paragraphs: [Paragraph] = []
    /// The paragraphs joined by newlines. The text view shows exactly this.
    private(set) var string = ""

    init(segments: [String]) {
        var parts: [String] = []
        var location = 0
        for segment in segments {
            let level = segment.prefix(while: { $0 == "#" }).count
            let text = level > 0
                ? String(segment.dropFirst(level).drop(while: { $0 == " " }))
                : segment
            let length = text.utf16.count
            paragraphs.append(Paragraph(text: text, heading: level, range: NSRange(location: location, length: length)))
            parts.append(text)
            location += length + 1
        }
        string = parts.joined(separator: "\n")
    }

    var count: Int { paragraphs.count }

    /// The paragraph a character falls in, counting the newline that ends it. Nil for an empty article.
    func paragraphIndex(at location: Int) -> Int? {
        guard !paragraphs.isEmpty else { return nil }
        return paragraphs.lastIndex { $0.range.location <= location } ?? 0
    }

    /// The paragraph at an index with its neighbours either side, joined by blank lines.
    /// Empty paragraphs are left out. Empty when the index is out of range.
    func context(around index: Int, radius: Int = 1) -> String {
        guard paragraphs.indices.contains(index) else { return "" }
        let low = max(0, index - radius)
        let high = min(paragraphs.count - 1, index + radius)
        return paragraphs[low...high]
            .map(\.text)
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    /// The headings in order, with the index of their paragraph.
    var headings: [(index: Int, level: Int, title: String)] {
        paragraphs.enumerated().compactMap { index, paragraph in
            paragraph.heading > 0 ? (index, paragraph.heading, paragraph.text) : nil
        }
    }
}
