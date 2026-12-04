import SwiftUI

/// Identifies a document for the reader window. Codable and Hashable so it can open a window.
struct ReaderRef: Codable, Hashable {
    var documentID: UUID
    var folderID: Folder.ID?
}

/// The reader window. Picks the right reader for the kind of document.
struct ReaderWindow: View {
    let ref: ReaderRef

    @Environment(AppModel.self) private var model

    var body: some View {
        if let document = model.library.folders.lazy.compactMap({ folder in folder.documents.first { $0.id == ref.documentID } }).first {
            switch document.kind {
            case .pdf:
                PDFReaderView(document: document, folderID: ref.folderID)
            case .article:
                ArticleReaderView(document: document, folderID: ref.folderID)
            case .epub:
                ContentUnavailableView("EPUB reading is coming next", systemImage: "book.closed")
            }
        } else {
            ContentUnavailableView("This document was removed", systemImage: "doc.badge.xmark")
        }
    }
}
