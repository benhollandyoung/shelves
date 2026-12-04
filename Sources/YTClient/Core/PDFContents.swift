import Foundation
import PDFKit

/// One line of a PDF's contents list: the title, how deep it sits, and the page it opens at.
struct PDFContentsEntry: Equatable {
    let title: String
    let depth: Int
    let page: Int
}

/// Builds the contents list for a PDF, and the text window sent with a selection to explain.
enum PDFContents {
    /// How many characters of the page go to the explanation, at most.
    static let contextLength = 1200

    /// The PDF's outline, flattened depth-first. Entries whose destination isn't a page of this document
    /// are left out, but their children are kept. A PDF with no usable outline lists every page instead.
    static func entries(in pdf: PDFDocument) -> [PDFContentsEntry] {
        var result: [PDFContentsEntry] = []
        if let root = pdf.outlineRoot {
            walk(root, depth: 0, in: pdf, into: &result)
        }
        if result.isEmpty {
            return (0..<pdf.pageCount).map { PDFContentsEntry(title: "Page \($0 + 1)", depth: 0, page: $0) }
        }
        return result
    }

    private static func walk(_ node: PDFOutline, depth: Int, in pdf: PDFDocument, into result: inout [PDFContentsEntry]) {
        for i in 0..<node.numberOfChildren {
            guard let child = node.child(at: i) else { continue }
            var childDepth = depth
            if let page = child.destination?.page {
                let index = pdf.index(for: page)
                if index != NSNotFound {
                    let title = (child.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    result.append(PDFContentsEntry(title: title.isEmpty ? "Untitled" : title, depth: depth, page: index))
                    childDepth = depth + 1
                }
            }
            walk(child, depth: childDepth, in: pdf, into: &result)
        }
    }

    /// The part of a page's text around a selected phrase, for the explanation's context.
    /// Short pages are sent whole. Long ones are cut to about `maxLength` characters, centred on the
    /// phrase and trimmed to whole words. If the phrase isn't found, the window starts at the top of the page.
    static func explanationWindow(pageText: String, phrase: String, maxLength: Int = contextLength) -> String {
        let text = pageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > maxLength, maxLength > 0 else { return text }

        let needle = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        let found: Range<String.Index>? = needle.isEmpty ? nil
            : text.range(of: needle, options: .caseInsensitive)
            ?? text.range(of: String(needle.prefix(40)), options: .caseInsensitive)
        var matchStart = 0
        var matchLength = 0
        if let found {
            matchStart = text.distance(from: text.startIndex, to: found.lowerBound)
            matchLength = text.distance(from: found.lowerBound, to: found.upperBound)
        }

        let low = min(max(matchStart + matchLength / 2 - maxLength / 2, 0), text.count - maxLength)
        var lowIndex = text.index(text.startIndex, offsetBy: low)
        var highIndex = text.index(lowIndex, offsetBy: maxLength)
        let unsnapped = String(text[lowIndex..<highIndex]).trimmingCharacters(in: .whitespacesAndNewlines)

        if low > 0, let space = text[lowIndex..<highIndex].firstIndex(where: \.isWhitespace) {
            lowIndex = space
        }
        if highIndex < text.endIndex, let space = text[lowIndex..<highIndex].lastIndex(where: \.isWhitespace), space > lowIndex {
            highIndex = space
        }
        let snapped = String(text[lowIndex..<highIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
        return snapped.isEmpty ? unsnapped : snapped
    }
}
