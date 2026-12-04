import SwiftUI
import AppKit

/// Phrases you've saved from transcripts, with their explanations. Newest first.
/// Flashcards gathered from explanations wait here until they're exported to Anki.
struct VocabularyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""
    @State private var exportMessage: String?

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
        .toolbar {
            ToolbarItem {
                Button {
                    exportFlashcards()
                } label: {
                    Label("Export Flashcards (\(model.flashcards.cards.count))", systemImage: "square.and.arrow.up")
                }
                .disabled(model.flashcards.cards.isEmpty)
                .help("Save the waiting flashcards as an Anki import file. This empties the pile.")
            }
        }
        .alert("Flashcards", isPresented: Binding(get: { exportMessage != nil }, set: { if !$0 { exportMessage = nil } })) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(exportMessage ?? "")
        }
    }

    /// Saves the pile as an Anki file, and empties it only once the file is written.
    private func exportFlashcards() {
        let cards = model.flashcards.cards
        guard !cards.isEmpty else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "shelves-flashcards-\(Date().formatted(.iso8601.year().month().day())).txt"
        panel.allowedContentTypes = [.plainText]
        panel.message = "Import this file in Anki: File → Import, and choose tab-separated text."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try AnkiExport.text(for: cards).write(to: url, atomically: true, encoding: .utf8)
            model.flashcards.takeAll()
            exportMessage = "Saved \(cards.count) flashcard\(cards.count == 1 ? "" : "s") to \(url.lastPathComponent). The pile is empty again."
        } catch {
            exportMessage = "Couldn't save the file: \(error.localizedDescription)"
        }
    }

    private var filtered: [VocabularyEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return model.vocabulary.entries }
        return model.vocabulary.entries.filter {
            $0.phrase.localizedCaseInsensitiveContains(q) || $0.explanation.localizedCaseInsensitiveContains(q)
        }
    }
}
