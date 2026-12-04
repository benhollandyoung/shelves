import SwiftUI

/// The notes pane for a document. Notes are stored under the document's ID, like a video's are
/// under its video ID. The pane takes a video-shaped record, so the video notes code is reused as is.
extension Document {
    var noteTarget: Video {
        Video(id: id.uuidString, title: title, channel: "", publishedAt: nil,
              durationSeconds: 0, viewCount: nil, categoryID: nil)
    }
}

/// One entry in a reader's contents list.
struct OutlineItem: Identifiable, Hashable {
    let id: Int
    let title: String
    let depth: Int
}

/// The left-hand contents list, shared by the article and PDF readers.
struct ReaderOutline: View {
    let title: String
    let items: [OutlineItem]
    let onSelect: (OutlineItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(Theme.titleFont(18))
                .padding(12)
            Divider()
            if items.isEmpty {
                ContentUnavailableView("No contents", systemImage: "list.bullet", description: Text("This document has no headings or outline."))
            } else {
                List(items) { item in
                    Button {
                        onSelect(item)
                    } label: {
                        Text(item.title)
                            .font(.callout)
                            .lineLimit(2)
                            .padding(.leading, CGFloat(item.depth) * 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.sidebar)
            }
        }
        .frame(width: 240)
        .frame(maxHeight: .infinity)
        .background(.background.opacity(0.5))
    }
}

/// The two toolbar toggles: contents on the left, notes on the right. Both are off until asked for.
struct ReaderToggles: View {
    @Binding var showContents: Bool
    @Binding var showNotes: Bool

    var body: some View {
        Toggle(isOn: $showContents) {
            Label("Contents", systemImage: "sidebar.leading")
        }
        .toggleStyle(.button)
        .help("Show or hide the contents")

        Toggle(isOn: $showNotes) {
            Label("Notes", systemImage: "sidebar.trailing")
        }
        .toggleStyle(.button)
        .help("Show or hide your notes")
    }
}
