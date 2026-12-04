import Combine
import PDFKit
import SwiftUI

/// Shows one PDF with continuous scrolling and text selection. Remembers the page you stopped on,
/// and logs reading time as a session, the way the player logs watch time.
struct PDFReaderView: View {
    let document: Document
    let folderID: Folder.ID?

    @Environment(AppModel.self) private var model
    @State private var pdf: PDFDocument?
    @State private var loadFailed = false
    @State private var started = Date()
    @State private var flushedSeconds = 0
    @State private var ticker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if let pdf {
                PDFKitView(pdf: pdf, startPage: document.lastPage, onPageChange: savePage)
            } else if loadFailed {
                ContentUnavailableView("This PDF's file is missing", systemImage: "doc.badge.xmark")
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 480, minHeight: 360)
        .navigationTitle(document.title)
        .task { load() }
        .onReceive(ticker) { _ in flush() }
        .onDisappear { flush() }
    }

    private func load() {
        guard pdf == nil, let fileName = document.fileName else {
            loadFailed = document.fileName == nil
            return
        }
        if let opened = PDFDocument(url: DocumentFiles.url(for: fileName)), !opened.isLocked {
            pdf = opened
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
    let onPageChange: (Int, Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPageChange: onPageChange)
    }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.document = pdf
        context.coordinator.observe(view)

        let page = min(max(startPage, 0), max(pdf.pageCount - 1, 0))
        if let target = pdf.page(at: page) {
            context.coordinator.restoreTarget = page
            view.go(to: target)
            // Layout can report page 0 after the jump, so stop ignoring reports after a moment.
            let coordinator = context.coordinator
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak coordinator] in
                coordinator?.restoreTarget = nil
            }
        }
        return view
    }

    func updateNSView(_ nsView: PDFView, context: Context) {}

    final class Coordinator: NSObject {
        let onPageChange: (Int, Int) -> Void
        /// While set, page reports that differ from it are ignored, so the first layout doesn't overwrite the saved page.
        var restoreTarget: Int?
        private var observer: NSObjectProtocol?

        init(onPageChange: @escaping (Int, Int) -> Void) {
            self.onPageChange = onPageChange
        }

        func observe(_ view: PDFView) {
            observer = NotificationCenter.default.addObserver(
                forName: .PDFViewPageChanged, object: view, queue: .main
            ) { [weak self, weak view] _ in
                guard let self, let view, let document = view.document, let page = view.currentPage else { return }
                self.report(document.index(for: page), pageCount: document.pageCount)
            }
        }

        private func report(_ index: Int, pageCount: Int) {
            if let target = restoreTarget {
                guard index == target else { return }
                restoreTarget = nil
            }
            onPageChange(index, pageCount)
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}
