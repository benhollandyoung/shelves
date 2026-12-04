import Foundation

/// The kinds of reading the app can hold.
enum DocumentKind: String, Codable, CaseIterable {
    case pdf
    case article
    case epub
}

/// A document on a shelf: a PDF, an article from a web address, or (later) an EPUB.
/// The file itself, and its extracted text, live in the library folder. This record holds the rest.
struct Document: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var kind: DocumentKind
    /// The web address, for articles.
    var sourceURL: String?
    /// The stored file's name in the library folder, for PDFs and EPUBs.
    var fileName: String?
    var pageCount: Int = 0
    var addedAt = Date()
    /// Where reading stopped, as a fraction 0...1, and the page index for PDFs.
    var progress: Double = 0
    var lastPage: Int = 0
}

/// The text of a document, split into segments: a page for PDFs, a paragraph for articles.
/// Used for explanations' context, search, and reading without the original file.
struct DocumentText: Codable, Equatable {
    var segments: [String]
    var kind: DocumentKind
}

/// Stores each document's extracted text as JSON in the library folder.
struct DocumentTextStore {
    let directory: URL

    private func url(_ id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).text.json")
    }

    func save(_ text: DocumentText, for id: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(text).write(to: url(id), options: .atomic)
    }

    func delete(for id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
    }

    func load(for id: UUID) throws -> DocumentText? {
        guard FileManager.default.fileExists(atPath: url(id).path) else { return nil }
        return try JSONDecoder().decode(DocumentText.self, from: Data(contentsOf: url(id)))
    }
}
