import SwiftUI

/// Placeholder. The PDF reader replaces this.
struct PDFReaderView: View {
    let document: Document
    let folderID: Folder.ID?

    var body: some View {
        ContentUnavailableView(document.title, systemImage: "doc.richtext")
    }
}
