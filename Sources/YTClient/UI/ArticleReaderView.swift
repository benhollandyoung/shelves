import SwiftUI

/// Placeholder. The article reader replaces this.
struct ArticleReaderView: View {
    let document: Document
    let folderID: Folder.ID?

    var body: some View {
        ContentUnavailableView(document.title, systemImage: "newspaper")
    }
}
