import SwiftUI
import AppKit

/// Adds an article from a web address to a shelf. The address is typed into an alert. The download and
/// extraction run in a task, so the window stays responsive while the page loads.
enum ArticleImport {
    @MainActor
    static func run(model: AppModel, folderID: Folder.ID) {
        let alert = NSAlert()
        alert.messageText = "Add Article from Web Address"
        alert.informativeText = "Paste the address of a page. Its text is saved to this shelf, so you can read it here."
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        field.placeholderString = "https://"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        guard let url = ArticleFetch.validatedURL(field.stringValue) else {
            showError(ArticleFetchError.invalidURL.localizedDescription)
            return
        }

        Task { @MainActor in
            do {
                let page = try await ArticleFetch.fetch(url)
                let html = page.html
                let article = await Task.detached(priority: .userInitiated) {
                    ArticleExtract.extract(html: html)
                }.value
                guard !article.segments.isEmpty else { throw ArticleImportError.noText }

                let title = article.title.isEmpty ? (page.finalURL.host ?? url.absoluteString) : article.title
                let document = Document(title: title, kind: .article, sourceURL: page.finalURL.absoluteString)
                try model.documentTexts.save(DocumentText(segments: article.segments, kind: .article), for: document.id)
                model.library.addDocument(document, to: folderID)
            } catch {
                showError(error.localizedDescription)
            }
        }
    }

    @MainActor
    private static func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Could Not Add Article"
        alert.informativeText = message
        alert.runModal()
    }
}

enum ArticleImportError: LocalizedError {
    case noText

    var errorDescription: String? {
        switch self {
        case .noText: "No readable text was found on that page."
        }
    }
}
