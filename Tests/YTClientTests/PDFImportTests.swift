import AppKit
import PDFKit
import XCTest
@testable import YTClient

/// Builds small PDFs for tests: pages with a text layer, scanned-style image pages, and encrypted files.
enum PDFFixtures {
    enum PageContent {
        case blank
        case text(String)
        case scanned(String)
    }

    static func makePDF(at url: URL, pages: [PageContent], userPassword: String? = nil) throws {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        var aux: [CFString: Any] = [:]
        if let userPassword {
            aux[kCGPDFContextUserPassword] = userPassword
            aux[kCGPDFContextOwnerPassword] = userPassword + "-owner"
        }
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, aux.isEmpty ? nil : aux as CFDictionary) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for page in pages {
            ctx.beginPDFPage(nil)
            switch page {
            case .blank:
                break
            case .text(let string):
                let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = gc
                (string as NSString).draw(at: NSPoint(x: 72, y: 700), withAttributes: [.font: NSFont.systemFont(ofSize: 24)])
                NSGraphicsContext.restoreGraphicsState()
            case .scanned(let string):
                // Words go into a bitmap that is the only thing on the page, so there is no text layer.
                if let image = renderImage(string) {
                    ctx.draw(image, in: box)
                }
            }
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    static func renderImage(_ string: String) -> CGImage? {
        let width = 1600, height = 2000
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        (string as NSString).draw(at: NSPoint(x: 120, y: 1700),
                                  withAttributes: [.font: NSFont.systemFont(ofSize: 160, weight: .bold), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }
}

final class PDFPureLogicTests: XCTestCase {
    func testPageWithOnlyWhitespaceNeedsOCR() {
        XCTAssertTrue(PDFText.needsOCR(nil))
        XCTAssertTrue(PDFText.needsOCR(""))
        XCTAssertTrue(PDFText.needsOCR(" \n\t  "))
        XCTAssertFalse(PDFText.needsOCR("Hello"))
        XCTAssertFalse(PDFText.needsOCR("  x  "))
    }

    func testSegmentsUseTheTextLayerAndOCROnlyWhenMissing() {
        var ocrCalls: [Int] = []
        let layers = ["First page\n", "  ", "Third"]
        let segments = PDFText.segments(
            pageCount: 3,
            layerText: { layers[$0] },
            recognize: { ocrCalls.append($0); return "scanned \($0)" }
        )
        XCTAssertEqual(segments, ["First page", "scanned 1", "Third"])
        XCTAssertEqual(ocrCalls, [1])
    }

    func testReadingProgressIsPageFraction() {
        XCTAssertEqual(PDFText.progress(page: 0, pageCount: 11), 0)
        XCTAssertEqual(PDFText.progress(page: 5, pageCount: 11), 0.5, accuracy: 0.0001)
        XCTAssertEqual(PDFText.progress(page: 10, pageCount: 11), 1)
        XCTAssertEqual(PDFText.progress(page: 99, pageCount: 11), 1)
        XCTAssertEqual(PDFText.progress(page: 0, pageCount: 1), 1)
        XCTAssertEqual(PDFText.progress(page: 0, pageCount: 0), 0)
    }

    func testTitleComesFromMetadataWhenPresent() {
        XCTAssertEqual(PDFImportLogic.title(metadataTitle: "  Attention Is All You Need ", fileName: "paper.pdf"),
                       "Attention Is All You Need")
    }

    func testTitleFallsBackToFileNameWithoutExtension() {
        XCTAssertEqual(PDFImportLogic.title(metadataTitle: nil, fileName: "notes.v2.pdf"), "notes.v2")
        XCTAssertEqual(PDFImportLogic.title(metadataTitle: "   ", fileName: "scan.PDF"), "scan")
        XCTAssertEqual(PDFImportLogic.title(metadataTitle: nil, fileName: ".pdf"), "Untitled PDF")
    }

    func testStoredFileNameIsUniquePerImport() {
        let a = UUID(), b = UUID()
        XCTAssertEqual(PDFImportLogic.storedFileName(for: a), "\(a.uuidString).pdf")
        XCTAssertNotEqual(PDFImportLogic.storedFileName(for: a), PDFImportLogic.storedFileName(for: b))
    }
}

final class PDFLibraryProgressTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testUpdateDocumentSavesReadingPosition() {
        let url = dir.appendingPathComponent("library.json")
        let lib = Library(url: url)
        let shelf = lib.createFolder(named: "Papers")
        let doc = Document(title: "Paper", kind: .pdf, fileName: "p.pdf", pageCount: 10)
        lib.addDocument(doc, to: shelf)

        XCTAssertTrue(lib.updateDocument(doc.id) { $0.lastPage = 4; $0.progress = 0.4 })

        let saved = Library(url: url).folder(shelf)?.documents.first
        XCTAssertEqual(saved?.lastPage, 4)
        XCTAssertEqual(saved?.progress ?? 0, 0.4, accuracy: 0.0001)
    }

    func testUpdateMissingDocumentReturnsFalse() {
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        XCTAssertFalse(lib.updateDocument(UUID()) { $0.lastPage = 1 })
    }
}

final class PDFTextExtractionTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testTextLayerGivesOneSegmentPerPage() throws {
        let url = dir.appendingPathComponent("two.pdf")
        try PDFFixtures.makePDF(at: url, pages: [.text("Alpha page"), .text("Beta page")])
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let text = PDFText.extract(from: pdf)
        XCTAssertEqual(text.kind, .pdf)
        XCTAssertEqual(text.segments.count, 2)
        XCTAssertTrue(text.segments[0].contains("Alpha"))
        XCTAssertTrue(text.segments[1].contains("Beta"))
    }

    func testBlankPageIsOCRedWithoutCrashing() throws {
        let url = dir.appendingPathComponent("blank.pdf")
        try PDFFixtures.makePDF(at: url, pages: [.blank])
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let text = PDFText.extract(from: pdf)
        XCTAssertEqual(text.segments.count, 1)
        XCTAssertTrue(text.segments[0].isEmpty)
    }

    func testScannedPageIsRecognisedByVision() throws {
        let url = dir.appendingPathComponent("scan.pdf")
        try PDFFixtures.makePDF(at: url, pages: [.scanned("HELLO")])
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let text = PDFText.extract(from: pdf)
        XCTAssertTrue(text.segments[0].uppercased().contains("HELLO"), "OCR gave: \(text.segments[0])")
    }
}

final class PDFImporterTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    @MainActor
    func testImportCopiesFileAndAddsDocumentWithText() async throws {
        let source = dir.appendingPathComponent("My Paper.pdf")
        try PDFFixtures.makePDF(at: source, pages: [.text("Gamma one"), .text("Delta two")])
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let shelf = lib.createFolder(named: "Reading")
        let texts = DocumentTextStore(directory: dir.appendingPathComponent("texts"))
        let files = dir.appendingPathComponent("files", isDirectory: true)

        let doc = try await PDFImporter.importPDF(at: source, folderID: shelf, library: lib, texts: texts, filesDirectory: files)

        XCTAssertEqual(doc.kind, .pdf)
        XCTAssertEqual(doc.title, "My Paper")
        XCTAssertEqual(doc.pageCount, 2)
        let fileName = try XCTUnwrap(doc.fileName)
        XCTAssertEqual(fileName, PDFImportLogic.storedFileName(for: doc.id))
        XCTAssertTrue(FileManager.default.fileExists(atPath: files.appendingPathComponent(fileName).path))
        XCTAssertEqual(lib.folder(shelf)?.documents.map(\.id), [doc.id])
        let saved = try XCTUnwrap(try texts.load(for: doc.id))
        XCTAssertEqual(saved.segments.count, 2)
        XCTAssertTrue(saved.segments[1].contains("Delta"))
    }

    @MainActor
    func testLockedPDFIsReportedAsLocked() async throws {
        let source = dir.appendingPathComponent("secret.pdf")
        try PDFFixtures.makePDF(at: source, pages: [.text("Hidden")], userPassword: "open-sesame")
        let lib = Library(url: dir.appendingPathComponent("library.json"))
        let shelf = lib.createFolder(named: "Reading")
        let texts = DocumentTextStore(directory: dir.appendingPathComponent("texts"))

        do {
            _ = try await PDFImporter.importPDF(at: source, folderID: shelf, library: lib, texts: texts,
                                                filesDirectory: dir.appendingPathComponent("files"))
            XCTFail("A locked PDF should not import")
        } catch let error as PDFImportError {
            XCTAssertEqual(error, .locked)
        }
        XCTAssertEqual(lib.folder(shelf)?.documents.count, 0)
    }
}
