import Foundation
import Observation

/// A flashcard waiting to be exported: a phrase on the front, its explanation on the back.
struct Flashcard: Identifiable, Codable, Hashable {
    var id = UUID()
    var front: String
    var back: String
    var language: String
    var contentType: String
    var source: String
    var createdAt = Date()

    /// A card whose explanation has a Grammar section. Worked out from the text, so older cards need no migration.
    var isGrammar: Bool { ExplanationText.grammar(in: back) != nil }
}

/// Writes cards in the format Anki's text importer reads: tab-separated, with HTML enabled and the
/// tags in the third column.
enum AnkiExport {
    /// The deck exports go to unless the user picks another.
    static let defaultDeck = "Shelves"

    /// One row per card. With `reversed`, cards that have a translation also get a row that asks for it
    /// on the front and the phrase on the back.
    static func text(for cards: [Flashcard], deck: String? = nil, reversed: Bool = false) -> String {
        var lines = ["#separator:tab", "#html:true", "#tags column:3"]
        if let deck, !deck.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.append("#deck:\(deck.trimmingCharacters(in: .whitespaces))")
        }
        for card in cards {
            lines.append(row(card))
            if reversed, let translation = ExplanationText.translation(in: card.back) {
                lines.append(reverseRow(card, translation: translation))
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func row(_ card: Flashcard) -> String {
        let back = escape(card.back) + "<br>" + escape("Source: \(card.source)")
        return [escape(card.front), back, tags(for: card)].joined(separator: "\t")
    }

    static func reverseRow(_ card: Flashcard, translation: String) -> String {
        let back = escape(card.front) + "<br>" + escape("Source: \(card.source)")
        return [escape(translation), back, tags(for: card)].joined(separator: "\t")
    }

    /// Anki tags can't hold spaces, so each word is joined with a hyphen and lowercased.
    static func tags(for card: Flashcard) -> String {
        [card.language, card.contentType].map(tagWord).joined(separator: " ")
    }

    private static func tagWord(_ s: String) -> String {
        s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "-")
    }

    /// Escapes HTML, turns line breaks into <br>, and replaces tabs so they can't split a field.
    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
    }
}

/// The pile of cards being gathered. Each change rewrites `flashcards.txt` in Anki's format, so the
/// file is always current. Exporting hands the cards over and empties the pile.
@Observable
final class FlashcardStore {
    private(set) var cards: [Flashcard]
    let fileURL: URL
    private let store: JSONStore<[Flashcard]>

    init(directory: URL) {
        let store = JSONStore<[Flashcard]>(url: directory.appendingPathComponent("flashcards.json"))
        self.store = store
        fileURL = directory.appendingPathComponent("flashcards.txt")
        cards = (try? store.load()) ?? []
    }

    func add(_ card: Flashcard) {
        let key = card.front.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let i = cards.firstIndex(where: {
            $0.front.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key && $0.language == card.language
        }) {
            cards[i] = card
        } else {
            cards.insert(card, at: 0)
        }
        persist()
    }

    /// Returns every waiting card and clears the pile, for export.
    @discardableResult
    func takeAll() -> [Flashcard] {
        let taken = cards
        cards = []
        persist()
        return taken
    }

    func remove(_ id: UUID) {
        cards.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        try? store.save(cards)
        try? AnkiExport.text(for: cards).write(to: fileURL, atomically: true, encoding: .utf8)
    }
}

/// Choices made in the export sheet before the Anki file is written.
struct FlashcardExportOptions: Equatable {
    var deck = AnkiExport.defaultDeck
    /// Also write a card that asks for the translation on the front.
    var reverse = false
}
