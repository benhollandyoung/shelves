import Foundation

/// Which addresses the player may load inside the app. Anything else, such as a "Watch on YouTube"
/// link, opens in the default browser.
enum EmbedPolicy {
    static func allowsInside(_ url: URL) -> Bool {
        if url.absoluteString == "about:blank" { return true }
        guard let host = url.host?.lowercased() else { return false }
        if host == "ytclient.local" { return true }
        return host == "www.youtube-nocookie.com" && url.path.hasPrefix("/embed/")
    }
}
