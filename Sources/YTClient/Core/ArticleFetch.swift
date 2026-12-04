import Foundation

/// A downloaded page and the address it finally came from, after redirects.
struct FetchedPage {
    let html: String
    let finalURL: URL
}

enum ArticleFetchError: LocalizedError {
    case invalidURL
    case notHTML
    case httpStatus(Int)
    case unreadable
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Enter a web address that starts with http:// or https://."
        case .notHTML: "That address is not a web page. Only HTML pages can be added as articles."
        case .httpStatus(let code): "The page could not be loaded (HTTP \(code))."
        case .unreadable: "The page could not be read."
        case .network(let message): "The page could not be reached. \(message)"
        }
    }
}

/// Downloads a web page for the article importer. Redirects are followed.
enum ArticleFetch {
    static let timeout: TimeInterval = 15
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        return URLSession(configuration: configuration)
    }()

    /// Turns what the person typed into an http or https URL. A missing scheme gets https.
    /// Returns nil for anything else, including other schemes and hostless input.
    static func validatedURL(_ input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let hasScheme = text.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:", options: .regularExpression) != nil
        if !hasScheme {
            text = "https://" + text
        }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }

    /// Whether a Content-Type header describes an HTML page. A missing header is allowed.
    static func isHTMLContentType(_ header: String?) -> Bool {
        guard let header else { return true }
        let mime = header.split(separator: ";").first
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        return mime == "text/html" || mime == "application/xhtml+xml"
    }

    static func fetch(_ url: URL) async throws -> FetchedPage {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml;q=0.9,*/*;q=0.5", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ArticleFetchError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw ArticleFetchError.unreadable }
        guard (200..<300).contains(http.statusCode) else { throw ArticleFetchError.httpStatus(http.statusCode) }
        guard isHTMLContentType(http.value(forHTTPHeaderField: "Content-Type")) else { throw ArticleFetchError.notHTML }
        return FetchedPage(html: decode(data, encodingName: http.textEncodingName), finalURL: http.url ?? url)
    }

    /// Decodes with the server's declared charset when it has one, then UTF-8, then Latin-1 as a last resort.
    static func decode(_ data: Data, encodingName: String?) -> String {
        if let encodingName {
            let cf = CFStringConvertIANACharSetNameToEncoding(encodingName as CFString)
            if cf != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let text = String(data: data, encoding: encoding) { return text }
            }
        }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
