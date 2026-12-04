import Combine
import PDFKit
import SwiftUI

/// Shows one PDF with continuous scrolling and text selection. Remembers the page you stopped on,
/// and logs reading time as a session, the way the player logs watch time. Has the same contents and
/// notes sidebars as the article reader, and explains selected text in a popover.
struct PDFReaderView: View {
    let document: Document
    let folderID: Folder.ID?

    @Environment(AppModel.self) private var model
    @State private var pdf: PDFDocument?
    @State private var loadFailed = false
    @State private var started = Date()
    @State private var flushedSeconds = 0
    @State private var ticker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    @State private var showContents = false
    @State private var showNotes = false
    @State private var entries: [PDFContentsEntry] = []
    /// The document's language, detected once from its whole text. Nil when it can't be told.
    @State private var language: String?
    @State private var bridge = PDFReaderBridge()
    /// The live selection, and where it sits. Nil when nothing is selected.
    @State private var selection: PDFSelectionInfo?
    /// Where the popover points. Kept from the last explain, so it stays put while the popover is open.
    @State private var anchor: CGRect = .zero
    /// The explanation being shown in a popover beside the selection.
    @State private var request: ExplainRequest?
    @State private var requestCount = 0
    /// F or S, pressed while the PDF has focus, for the open explanation to act on.
    @State private var command: ExplainAction?

    var body: some View {
        Group {
            if let pdf {
                reader(pdf)
            } else if loadFailed {
                ContentUnavailableView("This PDF's file is missing", systemImage: "doc.badge.xmark")
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 480, minHeight: 360)
        .navigationTitle(document.title)
        .inspector(isPresented: $showNotes) {
            NotesPane(video: document.noteTarget)
                .inspectorColumnWidth(min: 260, ideal: 320, max: 480)
        }
        .toolbar {
            ToolbarItemGroup {
                ReaderToggles(showContents: $showContents, showNotes: $showNotes)
            }
        }
        .task { load() }
        .onReceive(ticker) { _ in flush() }
        .onDisappear { flush() }
    }

    private func reader(_ pdf: PDFDocument) -> some View {
        HStack(spacing: 0) {
            if showContents {
                ReaderOutline(title: "Contents", items: outlineItems) { item in
                    guard entries.indices.contains(item.id) else { return }
                    bridge.go(toPage: entries[item.id].page)
                }
                Divider()
            }
            PDFKitView(
                pdf: pdf,
                startPage: document.lastPage,
                bridge: bridge,
                onPageChange: savePage,
                onSelection: { info in
                    if selection != info { selection = info }
                },
                onKey: { key in handleKey(key) },
                onScroll: { request = nil }
            )
            .overlay(alignment: .topLeading) { explainBubble }
            .overlay(alignment: .topLeading) { popoverAnchor }
        }
    }

    private var outlineItems: [OutlineItem] {
        entries.enumerated().map { index, entry in
            OutlineItem(id: index, title: entry.title, depth: entry.depth)
        }
    }

    private func load() {
        guard pdf == nil, let fileName = document.fileName else {
            loadFailed = document.fileName == nil
            return
        }
        if let opened = PDFDocument(url: DocumentFiles.url(for: fileName)), !opened.isLocked {
            pdf = opened
            entries = PDFContents.entries(in: opened)
            let text = try? model.documentTexts.load(for: document.id)
            language = LanguageDetector.detect((text?.segments ?? []).joined(separator: "\n"))
        } else {
            loadFailed = true
        }
    }

    /// Saves the page and progress. Captures the library directly, so it works after the view is gone.
    private func savePage(_ index: Int, pageCount: Int) {
        let documentID = document.id
        let progress = PDFText.progress(page: index, pageCount: pageCount)
        model.library.updateDocument(documentID) { saved in
            saved.lastPage = index
            saved.progress = progress
        }
    }

    // MARK: - Explaining

    /// Return explains, Escape closes, and F and S act on an open explanation.
    private func handleKey(_ key: ExplainKey) -> Bool {
        guard let action = ExplainShortcut.action(for: key, hasSelection: selection != nil, popoverOpen: request != nil) else {
            return false
        }
        switch action {
        case .explain: explain()
        case .close: request = nil
        case .makeFlashcard, .saveVocabulary: command = action
        }
        return true
    }

    /// A small button just above the selection. Hidden while dragging, and while the explanation is open.
    @ViewBuilder
    private var explainBubble: some View {
        if let rect = selection?.rect, request == nil {
            // Above the selection, or below it when the selection is at the top of the view.
            let y = rect.minY >= 34 ? rect.minY - 30 : rect.maxY + 6
            Button {
                explain()
            } label: {
                Label("Explain", systemImage: "character.book.closed")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.small)
            .fixedSize()
            .offset(x: rect.minX, y: y)
            .help("Explain the selected text (Return)")
        }
    }

    /// A 1x1 view at the bottom centre of the selection, which the explanation popover points at.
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
                        model.vocabulary.add(
                            phrase: front, explanation: back,
                            videoID: document.id.uuidString, videoTitle: document.title
                        )
                    },
                    onClose: { self.request = nil }
                )
            }
    }

    private func explain() {
        guard let selection, let pdf, let page = pdf.page(at: selection.pageIndex) else { return }
        requestCount += 1
        anchor = selection.rect ?? anchor
        request = ExplainRequest(
            id: requestCount,
            phrase: selection.phrase,
            contextText: PDFContents.explanationWindow(pageText: page.string ?? "", phrase: selection.phrase),
            language: language
        )
    }

    private func makeFlashcard(front: String, back: String, language: String?) {
        let topic = model.interests.bestMatch(title: document.title, channel: "")?.label ?? "document"
        model.flashcards.add(Flashcard(
            front: front,
            back: back,
            language: language ?? "unknown",
            contentType: topic,
            source: document.title
        ))
    }

    /// Logs the time since the last flush as a reading session. Runs every minute and when the window closes.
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
            contentKind: .pdf
        ))
        flushedSeconds = target
    }
}

/// PDFKit's view, wrapped for SwiftUI. Text selection is on by default in PDFView, so it stays on.
private struct PDFKitView: NSViewRepresentable {
    let pdf: PDFDocument
    let startPage: Int
    let bridge: PDFReaderBridge
    let onPageChange: (Int, Int) -> Void
    /// Sent as the selection changes, and again when the mouse is released. Nil when nothing is selected.
    let onSelection: (PDFSelectionInfo?) -> Void
    /// Keys the explain flow may use. Returns true when the key was handled.
    let onKey: (ExplainKey) -> Bool
    /// The view scrolled or rescaled, so an open explanation no longer points at its selection.
    let onScroll: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> ExplainingPDFView {
        let view = ExplainingPDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.document = pdf
        bridge.view = view

        let coordinator = context.coordinator
        view.keyHandler = { [weak coordinator] key in coordinator?.parent.onKey(key) ?? false }
        view.mouseUpHandler = { [weak coordinator] in
            MainActor.assumeIsolated { coordinator?.reportSelection() }
        }
        coordinator.observe(view)
        // PDFView builds its internal scroll view lazily, so look for it once the view is on screen.
        Task { @MainActor [weak coordinator, weak view] in
            guard let coordinator, let view else { return }
            coordinator.observeScrolling(in: view)
        }

        let page = min(max(startPage, 0), max(pdf.pageCount - 1, 0))
        if let target = pdf.page(at: page) {
            coordinator.restoreTarget = page
            view.go(to: target)
            // Layout can report page 0 after the jump, so stop ignoring reports after a moment.
            Task { @MainActor [weak coordinator] in
                try? await Task.sleep(for: .seconds(1))
                coordinator?.restoreTarget = nil
            }
        }
        return view
    }

    func updateNSView(_ nsView: ExplainingPDFView, context: Context) {
        context.coordinator.parent = self
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: PDFKitView
        /// While set, page reports that differ from it are ignored, so the first layout doesn't overwrite the saved page.
        var restoreTarget: Int?
        private var observers: [NSObjectProtocol] = []

        init(parent: PDFKitView) {
            self.parent = parent
        }

        func observe(_ view: PDFView) {
            observers.append(NotificationCenter.default.addObserver(
                forName: .PDFViewPageChanged, object: view, queue: .main
            ) { [weak self, weak view] _ in
                // Every observer here is on the main queue, so the main actor is the right context.
                MainActor.assumeIsolated {
                    guard let self, let view, let document = view.document, let page = view.currentPage else { return }
                    self.report(document.index(for: page), pageCount: document.pageCount)
                }
            })
            observers.append(NotificationCenter.default.addObserver(
                forName: .PDFViewSelectionChanged, object: view, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.reportSelectionSoon() }
            })
            observers.append(NotificationCenter.default.addObserver(
                forName: .PDFViewScaleChanged, object: view, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.scrolled() }
            })
        }

        /// Watches the scroll view inside the PDF view. Scrolling closes an open explanation and moves the selection's rect.
        func observeScrolling(in view: PDFView) {
            guard let scroll = Self.findScrollView(in: view) else { return }
            scroll.contentView.postsBoundsChangedNotifications = true
            observers.append(NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.scrolled() }
            })
        }

        private static func findScrollView(in view: NSView) -> NSScrollView? {
            for subview in view.subviews {
                if let scroll = subview as? NSScrollView { return scroll }
                if let found = findScrollView(in: subview) { return found }
            }
            return nil
        }

        private func scrolled() {
            parent.onScroll()
            reportSelectionSoon()
        }

        /// Reports after the current pass, since selection and layout notifications arrive mid-update.
        private func reportSelectionSoon() {
            Task { @MainActor [weak self] in self?.reportSelection() }
        }

        /// Sends the current selection, with its position on screen unless the mouse is still down.
        func reportSelection() {
            let dragging = NSEvent.pressedMouseButtons & 1 != 0
            parent.onSelection(parent.bridge.selectionInfo(dragging: dragging))
        }

        private func report(_ index: Int, pageCount: Int) {
            if let target = restoreTarget {
                guard index == target else { return }
                restoreTarget = nil
            }
            parent.onPageChange(index, pageCount)
        }

        deinit {
            observers.forEach { NotificationCenter.default.removeObserver($0) }
        }
    }
}
