import SwiftUI

/// The documents on a shelf, with an import menu. Tapping a document opens it in a reader window.
struct DocumentsSection: View {
    let folder: Folder

    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(text: "Documents")
                Spacer()
                Menu {
                    Button("Import PDF…") { PDFImport.run(model: model, folderID: folder.id) }
                    Button("Add Article from Web Address…") { ArticleImport.run(model: model, folderID: folder.id) }
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .fixedSize()
            }
            if folder.documents.isEmpty {
                Text("Import a PDF or add an article to read it here.")
                    .foregroundStyle(.secondary)
            } else {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(folder.documents) { document in
                        Button {
                            openWindow(value: ReaderRef(documentID: document.id, folderID: folder.id))
                        } label: {
                            DocumentRow(document: document)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Remove from shelf", role: .destructive) {
                                model.library.removeDocument(document.id, from: folder.id)
                                discardFilesIfUnused(document)
                            }
                        }
                        Divider()
                    }
                }
            }
        }
    }
}

extension DocumentsSection {
    /// Deletes the document's files once no shelf still holds it.
    func discardFilesIfUnused(_ document: Document) {
        let stillHeld = model.library.folders.contains { $0.documents.contains { $0.id == document.id } }
        guard !stillHeld else { return }
        model.documentTexts.delete(for: document.id)
        if let name = document.fileName {
            try? FileManager.default.removeItem(at: DocumentFiles.url(for: name))
        }
    }
}

private struct DocumentRow: View {
    let document: Document

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Theme.accent)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(document.title).font(.system(.headline, design: .serif)).lineLimit(2)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if document.progress > 0 {
                Text("\(Int(document.progress * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var icon: String {
        switch document.kind {
        case .pdf: "doc.richtext"
        case .article: "newspaper"
        case .epub: "book.closed"
        }
    }

    private var subtitle: String {
        switch document.kind {
        case .pdf: document.pageCount > 0 ? "PDF · \(document.pageCount) pages" : "PDF"
        case .article: document.sourceURL ?? "Article"
        case .epub: "EPUB"
        }
    }
}
