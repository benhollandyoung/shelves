import SwiftUI

/// Clicks on links inside notes.
/// - Web links open in the browser.
/// - `[[wikilinks]]` and `#tags` search YouTube for their text, in the main window.
enum NoteLinks {
    @MainActor
    static func handler(model: AppModel, openMain: @escaping () -> Void) -> OpenURLAction {
        OpenURLAction { url in
            guard let term = searchTerm(for: url) else { return .systemAction }
            model.route = .desk
            Task { await model.search.search(term) }
            openMain()
            return .handled
        }
    }

    /// The text a note link stands for, or nil for ordinary web links.
    static func searchTerm(for url: URL) -> String? {
        guard let scheme = url.scheme, scheme == "obsidian-link" || scheme == "obsidian-tag" else { return nil }
        let prefix = scheme + "://"
        let raw = String(url.absoluteString.dropFirst(prefix.count))
        let term = (raw.removingPercentEncoding ?? raw).trimmingCharacters(in: .whitespaces)
        return term.isEmpty ? nil : term
    }
}
