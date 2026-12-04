import SwiftUI

/// Phrases you've saved from transcripts, with their explanations. Newest first.
struct VocabularyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""

    var body: some View {
        let entries = filtered
        Group {
            if model.vocabulary.entries.isEmpty {
                ContentUnavailableView(
                    "No saved words yet",
                    systemImage: "character.book.closed",
                    description: Text("Select words in a transcript, choose Explain, then save the ones you want to remember.")
                )
            } else if entries.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.phrase)
                                .font(.system(.title3, design: .serif).weight(.semibold))
                            Text(entry.explanation)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                            Text("From \(entry.videoTitle) · saved \(entry.savedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 6)
                        .contextMenu {
                            Button("Remove", role: .destructive) { model.vocabulary.remove(entry.id) }
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets { model.vocabulary.remove(entries[i].id) }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("Vocabulary")
        .searchable(text: $query, prompt: "Filter words")
    }

    private var filtered: [VocabularyEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return model.vocabulary.entries }
        return model.vocabulary.entries.filter {
            $0.phrase.localizedCaseInsensitiveContains(q) || $0.explanation.localizedCaseInsensitiveContains(q)
        }
    }
}
