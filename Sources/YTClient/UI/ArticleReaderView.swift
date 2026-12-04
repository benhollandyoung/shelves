import Combine
import SwiftUI
import AppKit

/// Reads an article saved from a web address: paragraphs in a centred serif column. Reading progress
/// is kept on the shelf, and each minute of reading is logged like watching is.
struct ArticleReaderView: View {
    let document: Document
    let folderID: Folder.ID?

    @Environment(AppModel.self) private var model
    /// nil while loading. The segments of the article otherwise.
    @State private var segments: [String]?
    /// Index of the furthest segment scrolled past. -1 when nothing has been passed.
    @State private var furthest = -1
    @State private var started = Date()
    @State private var flushedSeconds = 0
    @State private var ticker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    @State private var showContents = false
    @State private var showNotes = false

    private var sourceURL: URL? {
        document.sourceURL.flatMap(URL.init(string:))
    }

    var body: some View {
        Group {
            if let segments {
                if segments.isEmpty {
                    ContentUnavailableView("No text was saved for this article", systemImage: "newspaper")
                } else {
                    reader(segments)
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
        segments = text?.segments ?? []
    }

    /// The article's headings, as a contents list. Each heading is a segment starting with '#'.
    private func outlineItems(_ segments: [String]) -> [OutlineItem] {
        segments.enumerated().compactMap { index, text in
            let level = text.prefix(while: { $0 == "#" }).count
            guard level > 0 else { return nil }
            let title = text.dropFirst(level).drop(while: { $0 == " " })
            return OutlineItem(id: index, title: String(title), depth: level - 1)
        }
    }

    private func reader(_ segments: [String]) -> some View {
        ScrollViewReader { proxy in
          HStack(spacing: 0) {
            if showContents {
                ReaderOutline(title: "Contents", items: outlineItems(segments)) { item in
                    withAnimation { proxy.scrollTo(item.id, anchor: .top) }
                }
                Divider()
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(segments.indices, id: \.self) { index in
                        paragraph(segments[index])
                            .id(index)
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                proxy.frame(in: .named("reader")).maxY
                            } action: { maxY in
                                if maxY < 0 { passed(index, of: segments.count) }
                            }
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 40)
            }
            .coordinateSpace(name: "reader")
            .onAppear {
                // Resume at the paragraph after the last one passed.
                guard furthest >= 0 else { return }
                let target = min(furthest + 1, segments.count - 1)
                DispatchQueue.main.async {
                    proxy.scrollTo(target, anchor: .top)
                }
            }
          }
        }
    }

    @ViewBuilder
    private func paragraph(_ text: String) -> some View {
        let level = text.prefix(while: { $0 == "#" }).count
        if level > 0 {
            Text(text.dropFirst(level).drop(while: { $0 == " " }))
                .font(.system(size: level == 1 ? 30 : level == 2 ? 24 : 20, weight: .semibold, design: .serif))
                .padding(.top, 12)
        } else {
            Text(text)
                .font(.system(size: 18, design: .serif))
                .lineSpacing(7)
        }
    }

    /// Called when a paragraph has scrolled above the top of the reader. Saves progress only when it advances.
    private func passed(_ index: Int, of total: Int) {
        guard index > furthest else { return }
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
