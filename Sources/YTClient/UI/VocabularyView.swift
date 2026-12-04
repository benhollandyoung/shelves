import SwiftUI
import AppKit

/// The tabs of the vocabulary screen.
enum VocabularyTab: String, CaseIterable, Identifiable {
    case flashcards, grammar, words
    var id: Self { self }
    var label: String {
        switch self {
        case .flashcards: "All cards"
        case .grammar: "Grammar"
        case .words: "Vocabulary"
        }
    }
}

/// Phrases you've saved from transcripts, with their explanations. Newest first.
/// Flashcards gathered from explanations wait here until they're exported to Anki.
struct VocabularyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""
    @State private var exportMessage: String?
    @State private var showingExportOptions = false
    @State private var exportOptions = FlashcardExportOptions()
    /// Set when the options sheet is confirmed, and run once the sheet has gone.
    @State private var pendingExport: FlashcardExportOptions?
    @State private var tab: VocabularyTab = .flashcards

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $tab) {
                ForEach(VocabularyTab.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 320)
            .padding(12)
            Divider()
            switch tab {
            case .words: wordsList
            case .flashcards: flashcardsList(model.flashcards.cards, empty: "No flashcards waiting. Select a phrase in a transcript or article, choose Explain, then Make Flashcard.")
            case .grammar: flashcardsList(model.flashcards.cards.filter(\.isGrammar), empty: "No grammar cards yet. Cards whose explanation includes a Grammar section appear here.")
            }
        }
        .navigationTitle("Flashcards")
        .toolbar {
            ToolbarItem {
                Button {
                    showingExportOptions = true
                } label: {
                    Label("Export Flashcards (\(model.flashcards.cards.count))", systemImage: "square.and.arrow.up")
                }
                .disabled(model.flashcards.cards.isEmpty)
                .help("Save the waiting flashcards as an Anki import file. This empties the pile.")
            }
        }
        .sheet(isPresented: $showingExportOptions, onDismiss: runPendingExport) {
            ExportOptionsSheet(options: $exportOptions, count: model.flashcards.cards.count) {
                pendingExport = exportOptions
                showingExportOptions = false
            } onCancel: {
                showingExportOptions = false
            }
        }
        .alert("Flashcards", isPresented: Binding(get: { exportMessage != nil }, set: { if !$0 { exportMessage = nil } })) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(exportMessage ?? "")
        }
    }

    private func flashcardsList(_ cards: [Flashcard], empty: String) -> some View {
        Group {
            if cards.isEmpty {
                ContentUnavailableView("Nothing here yet", systemImage: "rectangle.stack", description: Text(empty))
            } else {
                List {
                    ForEach(cards) { card in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(card.front)
                                .font(.system(.title3, design: .serif).weight(.semibold))
                            Text(card.back)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineLimit(8)
                                .textSelection(.enabled)
                            Text("\(card.source) · \(card.language) · \(card.contentType)")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 6)
                        .contextMenu {
                            Button("Remove", role: .destructive) { model.flashcards.remove(card.id) }
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets { model.flashcards.remove(cards[i].id) }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private var wordsList: some View {
        let entries = filtered
        return Group {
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
        .searchable(text: $query, prompt: "Filter words")
    }

    private func runPendingExport() {
        guard let options = pendingExport else { return }
        pendingExport = nil
        exportFlashcards(options)
    }

    /// Saves the pile as an Anki file, and empties it only once the file is written.
    private func exportFlashcards(_ options: FlashcardExportOptions) {
        let cards = model.flashcards.cards
        guard !cards.isEmpty else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "shelves-flashcards-\(Date().formatted(.iso8601.year().month().day())).txt"
        panel.allowedContentTypes = [.plainText]
        panel.message = "Import this file in Anki: File → Import, and choose tab-separated text."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = AnkiExport.text(for: cards, deck: options.deck, reversed: options.reverse)
            try text.write(to: url, atomically: true, encoding: .utf8)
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

/// Asks what the Anki file should contain before the save panel opens.
private struct ExportOptionsSheet: View {
    @Binding var options: FlashcardExportOptions
    let count: Int
    let onExport: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Export flashcards").font(Theme.titleFont(22))
            Text("\(count) flashcard\(count == 1 ? "" : "s") will be written to a file for Anki.")
                .font(.callout)
                .foregroundStyle(.secondary)
            TextField("Deck", text: $options.deck)
                .textFieldStyle(.roundedBorder)
            Toggle("Add reverse cards (translation → phrase)", isOn: $options.reverse)
                .help("For each card with a translation, also write one that asks for the translation.")
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Export…", action: onExport)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 380)
    }
}
