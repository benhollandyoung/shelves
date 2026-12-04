import AppKit
import PDFKit

/// Lets SwiftUI talk to the PDF view, the way PlayerBridge does for the player. The contents list jumps
/// to pages through it, and it reads the current selection.
@MainActor
final class PDFReaderBridge {
    weak var view: PDFView?

    func go(toPage index: Int) {
        guard let view, let page = view.document?.page(at: index) else { return }
        view.go(to: page)
    }

    /// The selected phrase, the page it starts on, and where it sits in the view's top-left coordinates.
    /// The rect is nil while the mouse is still down, and when the selection is scrolled out of view.
    func selectionInfo(dragging: Bool) -> PDFSelectionInfo? {
        guard let view, let document = view.document, let selection = view.currentSelection,
              let page = selection.pages.first else { return nil }
        let phrase = (selection.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let index = document.index(for: page)
        guard !phrase.isEmpty, index != NSNotFound else { return nil }

        var rect: CGRect?
        if !dragging {
            // The selection's bounding box on the page, converted into the PDF view's coordinates.
            let inView = view.convert(selection.bounds(for: page), from: page)
            if view.bounds.intersects(inView) {
                let top = view.isFlipped ? inView.minY : view.bounds.height - inView.maxY
                rect = CGRect(x: inView.minX, y: top, width: inView.width, height: inView.height)
            }
        }
        return PDFSelectionInfo(phrase: phrase, pageIndex: index, rect: rect)
    }
}

/// A selection in a PDF, as the reader needs it: the text, its page index, and its position on screen.
struct PDFSelectionInfo: Equatable {
    let phrase: String
    let pageIndex: Int
    let rect: CGRect?
}

/// A PDF view that passes the explain keys up, and offers "Explain Selection" in its context menu.
final class ExplainingPDFView: PDFView {
    var keyHandler: ((ExplainKey) -> Bool)?
    var mouseUpHandler: (() -> Void)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        if currentSelection?.string?.isEmpty == false {
            let item = NSMenuItem(title: "Explain Selection", action: #selector(explainSelection), keyEquivalent: "")
            item.target = self
            menu.insertItem(item, at: 0)
            menu.insertItem(.separator(), at: 1)
        }
        return menu
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        mouseUpHandler?()
    }

    override func keyDown(with event: NSEvent) {
        // ⌘E is the system's Use Selection for Find, so the explain keys are bare keys only.
        if event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
           let key = Self.explainKey(for: event),
           keyHandler?(key) == true {
            return
        }
        super.keyDown(with: event)
    }

    private static func explainKey(for event: NSEvent) -> ExplainKey? {
        switch event.keyCode {
        case 36, 76: return .returnKey      // Return and the keypad's Enter
        case 53: return .escape
        default:
            guard let c = event.charactersIgnoringModifiers?.first else { return nil }
            return .character(c)
        }
    }

    @objc private func explainSelection() {
        _ = keyHandler?(.returnKey)
    }
}
