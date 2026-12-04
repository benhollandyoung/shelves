import Foundation
import PDFKit

enum PDFImportError: LocalizedError, Equatable {
    /// The PDF needs a password to open.
    case locked
    /// The file isn't a PDF that PDFKit can open.
    case unreadable

    var errorDescription: String? {
        switch self {
        case .locked: "This PDF is password-protected. Shelves can only import PDFs that open without a password."
        case .unreadable: "This file isn't a PDF that Shelves can open."
        }
    }
}

/// The pure parts of importing a PDF.
enum PDFImportLogic {
    /// The PDF's own title when it has one, otherwise the file name without its extension.
    static func title(metadataTitle: String?, fileName: String) -> String {
        let fromMetadata = (metadataTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !fromMetadata.isEmpty { return fromMetadata }
        // Cut at the last dot by hand. NSString doesn't treat a bare ".pdf" as having an extension.
        let stem = fileName.lastIndex(of: ".").map { String(fileName[..<$0]) } ?? fileName
        let base = stem.trimmingCharacters(in: .whitespacesAndNewlines)
        return base.isEmpty ? "Untitled PDF" : base
    }

    /// The name a copied PDF is stored under. Based on the document's ID, so names never collide.
    static func storedFileName(for id: UUID) -> String {
        "\(id.uuidString).pdf"
    }
}

/// Imports a PDF onto a shelf: copies the file into the library, extracts its text, and records it.
enum PDFImporter {
    /// What reading the file produces. Built off the main actor.
    struct Extracted: Sendable {
        var title: String
        var pageCount: Int
        var text: DocumentText
    }

    /// Opens, OCRs and copies the PDF on a background task, then records the document on the main actor.
    @MainActor
    static func importPDF(
        at source: URL,
        folderID: Folder.ID,
        library: Library,
        texts: DocumentTextStore,
        filesDirectory: URL = DocumentFiles.directory
    ) async throws -> Document {
        let id = UUID()
        let fileName = PDFImportLogic.storedFileName(for: id)
        let destination = filesDirectory.appendingPathComponent(fileName)

        let extracted = try await Task.detached(priority: .userInitiated) {
            try PDFImporter.extract(from: source, copyingTo: destination)
        }.value

        do {
            try texts.save(extracted.text, for: id)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }

        let document = Document(
            id: id,
            title: extracted.title,
            kind: .pdf,
            fileName: fileName,
            pageCount: extracted.pageCount
        )
        library.addDocument(document, to: folderID)
        return document
    }

    /// Reads the PDF's text and title, then copies the file. Runs off the main actor.
    static func extract(from source: URL, copyingTo destination: URL) throws -> Extracted {
        guard let pdf = PDFDocument(url: source) else { throw PDFImportError.unreadable }
        if pdf.isLocked { throw PDFImportError.locked }

        let title = PDFImportLogic.title(
            metadataTitle: pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
            fileName: source.lastPathComponent
        )
        let text = PDFText.extract(from: pdf)

        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: destination)
        return Extracted(title: title, pageCount: pdf.pageCount, text: text)
    }
}
