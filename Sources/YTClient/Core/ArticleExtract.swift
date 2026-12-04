import Foundation
import SwiftSoup

/// The title and readable text of a web page.
struct ExtractedArticle: Equatable {
    var title: String
    /// One entry per paragraph, in page order. A heading is prefixed with one "#" per level, e.g. "## Background".
    var segments: [String]
}

/// Pulls the main text out of a web page. A simple readability-style pass: drop page chrome,
/// find the element most likely to hold the article, and keep its headings and paragraphs.
enum ArticleExtract {
    private static let removedTags = ["script", "style", "noscript", "nav", "header", "footer", "aside", "form", "iframe", "svg"]
    private static let removedRoles = ["navigation", "banner", "complementary"]
    /// Shorter paragraphs are usually menu items, captions or bylines.
    private static let minParagraphLength = 40

    static func extract(html: String) -> ExtractedArticle {
        guard let page = try? SwiftSoup.parse(html) else {
            return ExtractedArticle(title: "", segments: [])
        }
        let title = pageTitle(page)
        removeChrome(from: page)
        guard let root = contentRoot(in: page) else {
            return ExtractedArticle(title: title, segments: [])
        }
        return ExtractedArticle(title: title, segments: segments(in: root))
    }

    /// Collapses runs of whitespace (including newlines and non-breaking spaces) to single spaces.
    static func collapse(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    // MARK: Steps

    private static func pageTitle(_ page: SwiftSoup.Document) -> String {
        let og = try? page.select("meta[property=og:title]").first()?.attr("content")
        let tag = try? page.title()
        for candidate in [og ?? nil, tag] {
            if let candidate {
                let text = collapse(candidate)
                if !text.isEmpty { return text }
            }
        }
        return ""
    }

    private static func removeChrome(from page: SwiftSoup.Document) {
        for tag in removedTags {
            _ = try? page.select(tag).remove()
        }
        for role in removedRoles {
            _ = try? page.select("[role=\(role)]").remove()
        }
    }

    /// The element holding the article. Prefers an <article>, then <main>, then the div or section
    /// with the most paragraph text. Among candidates of the same kind, the one with the most paragraph text wins.
    private static func contentRoot(in page: SwiftSoup.Document) -> Element? {
        for selector in ["article", "main"] {
            let candidates = (try? page.select(selector).array()) ?? []
            if let best = candidates.max(by: { paragraphLength(in: $0) < paragraphLength(in: $1) }),
               paragraphLength(in: best) > 0 {
                return best
            }
        }
        let containers = (try? page.select("div, section").array()) ?? []
        if let best = containers.max(by: { paragraphLength(in: $0) < paragraphLength(in: $1) }),
           paragraphLength(in: best) > 0 {
            return best
        }
        return page.body()
    }

    private static func paragraphLength(in element: Element) -> Int {
        let paragraphs = (try? element.select("p").array()) ?? []
        return paragraphs.reduce(0) { $0 + collapse((try? $1.text()) ?? "").count }
    }

    /// Headings and paragraphs under the root, in document order.
    private static func segments(in root: Element) -> [String] {
        guard let blocks = try? root.select("h1, h2, h3, h4, h5, h6, p") else { return [] }
        var out: [String] = []
        for block in blocks {
            let text = collapse((try? block.text()) ?? "")
            guard !text.isEmpty else { continue }
            let tag = block.tagName().lowercased()
            if tag == "p" {
                if text.count >= minParagraphLength { out.append(text) }
            } else if let level = Int(tag.dropFirst()) {
                out.append(String(repeating: "#", count: level) + " " + text)
            }
        }
        return out
    }
}
