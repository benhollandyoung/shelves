import Foundation
import Observation

/// A phrase saved from a transcript, with the explanation it was given.
struct VocabularyEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var phrase: String
    var explanation: String
    var videoID: String
    var videoTitle: String
    var savedAt = Date()
}

/// Saved phrases, one per phrase (ignoring case). Saving the same phrase again updates its explanation.
@Observable
final class VocabularyStore {
    private(set) var entries: [VocabularyEntry]
    private let store: JSONStore<[VocabularyEntry]>

    init(url: URL) {
        let store = JSONStore<[VocabularyEntry]>(url: url)
        self.store = store
        entries = (try? store.load()) ?? []
    }

    func add(phrase: String, explanation: String, videoID: String, videoTitle: String) {
        let clean = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let i = entries.firstIndex(where: { $0.phrase.caseInsensitiveCompare(clean) == .orderedSame }) {
            entries[i].explanation = explanation
            entries[i].savedAt = Date()
        } else {
            entries.insert(VocabularyEntry(phrase: clean, explanation: explanation, videoID: videoID, videoTitle: videoTitle), at: 0)
        }
        persist()
    }

    func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        try? store.save(entries)
    }
}
