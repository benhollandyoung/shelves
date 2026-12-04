import AppKit
import Foundation
import PDFKit
import Vision

/// Text extraction for PDFs. Pages with a text layer use it. Pages without one (scans) go through Vision OCR.
enum PDFText {
    /// A page needs OCR when it has no text layer, or only whitespace in it.
    static func needsOCR(_ pageText: String?) -> Bool {
        (pageText ?? "").allSatisfy(\.isWhitespace)
    }

    /// One trimmed segment per page. `recognize` runs only for pages that `needsOCR` says need it.
    static func segments(pageCount: Int, layerText: (Int) -> String?, recognize: (Int) -> String) -> [String] {
        (0..<max(pageCount, 0)).map { index in
            let layer = layerText(index)
            if needsOCR(layer) {
                return recognize(index).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return (layer ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// The whole document's text, one segment per page.
    static func extract(from pdf: PDFDocument) -> DocumentText {
        let segments = segments(
            pageCount: pdf.pageCount,
            layerText: { pdf.page(at: $0)?.string },
            recognize: { index in
                guard let page = pdf.page(at: index) else { return "" }
                return recognizeText(on: page)
            }
        )
        return DocumentText(segments: segments, kind: .pdf)
    }

    /// Reading position as a fraction: 0 at the first page, 1 at the last. A one-page document is done once opened.
    static func progress(page: Int, pageCount: Int) -> Double {
        guard pageCount > 0 else { return 0 }
        guard pageCount > 1 else { return 1 }
        return min(max(Double(page) / Double(pageCount - 1), 0), 1)
    }

    /// OCRs one page: renders it at about twice its size, then runs Vision's accurate recogniser.
    /// Blocking, so call it off the main thread.
    static func recognizeText(on page: PDFPage) -> String {
        let bounds = page.bounds(for: .mediaBox)
        let size = NSSize(width: bounds.width * 2, height: bounds.height * 2)
        let image = page.thumbnail(of: size, for: .mediaBox)
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return "" }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
        } catch {
            return ""
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }
}
