import Combine
import SwiftUI
import AppKit

/// Reads an article saved from a web address: the text in a centred serif column, with headings.
/// Drag or double-click to select words and explain them, as in the transcript. Reading progress
/// is kept on the shelf, and each minute of reading is logged like watching is.
struct ArticleReaderView: View {
    let document: Document
    let folderID: Folder.ID?

    @Environment(AppModel.self) private var model
    /// nil while loading. The article's paragraphs otherwise.
    @State private var layout: ArticleLayout?
    /// The article's language as detected from its text, or nil when it can't be told.
    @State private var language: String?
    /// Index of the furthest paragraph scrolled past. -1 when nothing has been passed.
    @State private var furthest = -1
    @State private var started = Date()
    @State private var flushedSeconds = 0
    @State private var ticker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    @State private var showContents = false
    @State private var showNotes = false
    /// The live selection, and where it sits. Nil when nothing is selected.
    @State private var selection: ArticleSelection?
    /// Where the popover points. Kept from the last explain, so it stays put while the popover is open.
    @State private var anchor: CGRect = .zero
    /// The explanation being shown in a popover beside the selection.
    @State private var request: ExplainRequest?
    @State private var requestCount = 0
    /// F or S, pressed while the article has focus, for the open explanation to act on.
    @State private var command: ExplainAction?
    /// A contents entry asked for, so the article scrolls to its heading.
    @State private var jump: ArticleJump?
    @State private var jumpCount = 0

    private var sourceURL: URL? {
        document.sourceURL.flatMap(URL.init(string:))
    }

    /// The selected words, if there are any.
    private var selectedPhrase: String? {
        let phrase = selection?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return phrase.isEmpty ? nil : phrase
    }

    var body: some View {
        Group {
            if let layout {
                if layout.count == 0 {
                    ContentUnavailableView("No text was saved for this article", systemImage: "newspaper")
                } else {
                    reader(layout)
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(document.title)
        .inspector(isPresented: $showNotes) {
            NotesPane(video: document.noteTarget)
                .inspectorColumnWidth(min: 260, ideal: 320, max: 480)
        }
        .toolbar {
            if let sourceURL {
                ToolbarItem {
                    Button {
                        NSWorkspace.shared.open(sourceURL)
                    } label: {
                        Label("Open Original", systemImage: "safari")
                    }
                    .help("Open the original page in your browser")
                    .tint(Theme.accent)
                }
            }
            ToolbarItemGroup {
                ReaderToggles(showContents: $showContents, showNotes: $showNotes)
            }
        }
        .onAppear {
            load()
            furthest = document.progress > 0 ? document.lastPage : -1
        }
        .onReceive(ticker) { _ in flush() }
        .onDisappear { flush() }
    }

    private func load() {
        let text = try? model.documentTexts.load(for: document.id)
        let built = ArticleLayout(segments: text?.segments ?? [])
        layout = built
        language = LanguageDetector.detect(built.string)
    }

    private func reader(_ layout: ArticleLayout) -> some View {
        HStack(spacing: 0) {
            if showContents {
                ReaderOutline(title: "Contents", items: outlineItems(layout)) { item in
                    jumpCount += 1
                    jump = ArticleJump(paragraph: item.id, serial: jumpCount)
                }
                Divider()
            }
            ArticleTextView(
                layout: layout,
                restoreTo: restoreTarget(layout),
                jump: jump,
                onSelect: { selection = $0 },
                onKey: { key in handleKey(key, layout: layout) },
                onScroll: { request = nil },
                onPassed: { passed($0, of: layout.count) }
            )
            .overlay(alignment: .topLeading) { explainBubble(layout) }
            .overlay(alignment: .topLeading) { popoverAnchor }
        }
    }

    /// The paragraph after the last one read, when the article has been read before.
    private func restoreTarget(_ layout: ArticleLayout) -> Int? {
        guard document.progress > 0 else { return nil }
        return min(document.lastPage + 1, layout.count - 1)
    }

    /// The article's headings, as a contents list.
    private func outlineItems(_ layout: ArticleLayout) -> [OutlineItem] {
        layout.headings.map { OutlineItem(id: $0.index, title: $0.title, depth: $0.level - 1) }
    }

    /// Return explains, Escape closes, and F and S act on an open explanation.
    private func handleKey(_ key: ExplainKey, layout: ArticleLayout) -> Bool {
        guard let action = ExplainShortcut.action(for: key, hasSelection: selectedPhrase != nil, popoverOpen: request != nil) else {
            return false
        }
        switch action {
        case .explain: explain(layout)
        case .close: request = nil
        case .makeFlashcard, .saveVocabulary: command = action
        }
        return true
    }

    /// A small button just above the selection. Hidden while dragging, and while the explanation is open.
    @ViewBuilder
    private func explainBubble(_ layout: ArticleLayout) -> some View {
        if let rect = selection?.rect, selectedPhrase != nil, request == nil {
            // Above the selection, or below it when the selection is at the top of the view.
            let y = rect.minY >= 34 ? rect.minY - 30 : rect.maxY + 6
            Button {
                explain(layout)
            } label: {
                Label("Explain", systemImage: "character.book.closed")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.small)
            .fixedSize()
            .offset(x: rect.minX, y: y)
            .help("Explain the selected words (Return)")
        }
    }

    /// A 1x1 view at the bottom of the selection, which the explanation popover points at.
    private var popoverAnchor: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .offset(x: anchor.midX, y: anchor.maxY)
            .popover(item: $request, arrowEdge: .top) { request in
                SelectionExplainer(
                    phrase: request.phrase,
                    contextText: request.contextText,
                    language: request.language,
                    command: $command,
                    onSaveFlashcard: { front, back in
                        makeFlashcard(front: front, back: back, language: request.language)
                    },
                    onSaveVocabulary: { front, back in
                        model.vocabulary.add(phrase: front, explanation: back, videoID: document.id.uuidString, videoTitle: document.title)
                    },
                    onClose: { self.request = nil }
                )
            }
    }

    /// The context is the paragraph the selection starts in, with its neighbours.
    private func explain(_ layout: ArticleLayout) {
        guard let phrase = selectedPhrase, let selection else { return }
        requestCount += 1
        anchor = selection.rect ?? anchor
        request = ExplainRequest(
            id: requestCount,
            phrase: phrase,
            contextText: layout.context(around: selection.paragraph),
            language: language
        )
    }

    private func makeFlashcard(front: String, back: String, language: String?) {
        let topic = model.interests.bestMatch(title: document.title, channel: "")?.label ?? "article"
        model.flashcards.add(Flashcard(
            front: front,
            back: back,
            language: language ?? "unknown",
            contentType: topic,
            source: document.title
        ))
    }

    /// Called as the reader scrolls, with the last paragraph passed. Saves progress only when it advances.
    private func passed(_ index: Int, of total: Int) {
        guard index >= 0, index > furthest else { return }
        furthest = index
        model.library.setReadingProgress(
            document.id,
            progress: Double(index + 1) / Double(total),
            lastPage: index
        )
    }

    /// Logs the time since the last flush as a reading session. Modelled on the player's flush.
    private func flush() {
        let target = Int(Date().timeIntervalSince(started))
        let delta = target - flushedSeconds
        guard delta > 0 else { return }
        model.viewing.record(WatchSession(
            videoID: document.id.uuidString,
            title: document.title,
            channel: "",
            folderID: folderID,
            startedAt: Date().addingTimeInterval(-Double(delta)),
            seconds: delta,
            contentKind: .article
        ))
        flushedSeconds = target
    }
}
