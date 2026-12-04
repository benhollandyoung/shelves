import SwiftUI
import AppKit

/// The selected words, the paragraph they start in, and where they sit in the article view.
struct ArticleSelection: Equatable {
    let text: String
    let paragraph: Int
    /// Where the first line of the selection sits, in the view's top-left coordinates. Nil while the
    /// mouse is still dragging, and when the selection has scrolled out of view.
    let rect: CGRect?
}

/// A request to scroll to a paragraph. The serial makes each request distinct, so asking twice for
/// the same paragraph still scrolls.
struct ArticleJump: Equatable {
    let paragraph: Int
    let serial: Int
}

/// The whole article in one selectable text view, with headings styled. Drag or double-click to
/// select words, then explain them. The view reports the paragraph being read as it scrolls.
struct ArticleTextView: NSViewRepresentable {
    /// The column width the text is laid out in. Wider windows get margins either side.
    static let columnWidth: CGFloat = 680

    let layout: ArticleLayout
    /// The paragraph to scroll to once, when the article first appears.
    let restoreTo: Int?
    let jump: ArticleJump?
    /// Sent as the selection changes, and again when the mouse is released, with its position.
    let onSelect: (ArticleSelection?) -> Void
    /// Keys the explain flow may use. Returns true when the key was handled.
    let onKey: (ExplainKey) -> Bool
    /// The reader scrolled by hand.
    let onScroll: () -> Void
    /// The index of the last paragraph scrolled past, or -1. Sent as the view scrolls.
    let onPassed: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.contentView.postsBoundsChangedNotifications = true

        let textView = ExplainingTextView(frame: .zero)
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.postsFrameChangedNotifications = true
        textView.delegate = context.coordinator
        let coordinator = context.coordinator
        textView.explainHandler = { [weak coordinator] in coordinator?.explainSelection() }
        textView.mouseUpHandler = { [weak coordinator] in coordinator?.reportSelection() }
        textView.keyHandler = { [weak coordinator] key in coordinator?.parent.onKey(key) ?? false }
        coordinator.textView = textView
        coordinator.scrollView = scroll
        scroll.documentView = textView

        let center = NotificationCenter.default
        center.addObserver(coordinator, selector: #selector(Coordinator.userScrolled),
                           name: NSScrollView.didLiveScrollNotification, object: scroll)
        center.addObserver(coordinator, selector: #selector(Coordinator.viewportChanged),
                           name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        center.addObserver(coordinator, selector: #selector(Coordinator.frameChanged),
                           name: NSView.frameDidChangeNotification, object: textView)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? ExplainingTextView else { return }
        let coordinator = context.coordinator
        coordinator.parent = self

        if coordinator.layout != layout {
            coordinator.layout = layout
            textView.textStorage?.setAttributedString(Self.styled(layout))
            coordinator.applyColumn()
            coordinator.reportPassed()
        }
        if !coordinator.restoreDone, let restoreTo {
            coordinator.restoreDone = true
            DispatchQueue.main.async { [weak coordinator] in
                coordinator?.scroll(toParagraph: restoreTo)
            }
        }
        if let jump, jump != coordinator.lastJump {
            coordinator.lastJump = jump
            DispatchQueue.main.async { [weak coordinator] in
                coordinator?.scroll(toParagraph: jump.paragraph)
            }
        }
    }

    /// The article's text with its styling: serif body text, headings larger and bolder.
    static func styled(_ layout: ArticleLayout) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for (i, paragraph) in layout.paragraphs.enumerated() {
            let style = NSMutableParagraphStyle()
            let font: NSFont
            if paragraph.heading > 0 {
                let size: CGFloat = paragraph.heading == 1 ? 30 : paragraph.heading == 2 ? 24 : 20
                font = serif(size: size, weight: .semibold)
                style.paragraphSpacingBefore = 12
                style.paragraphSpacing = 6
            } else {
                font = serif(size: 18, weight: .regular)
                style.lineSpacing = 7
                style.paragraphSpacing = 18
            }
            let suffix = i < layout.count - 1 ? "\n" : ""
            out.append(NSAttributedString(string: paragraph.text + suffix, attributes: [
                .font: font,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: style,
            ]))
        }
        return out
    }

    private static func serif(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ArticleTextView
        var layout: ArticleLayout?
        var restoreDone = false
        var lastJump: ArticleJump?
        weak var textView: NSTextView?
        weak var scrollView: NSScrollView?

        init(parent: ArticleTextView) {
            self.parent = parent
        }

        @objc func userScrolled() {
            parent.onScroll()
        }

        /// The view moved or scrolled, so the reading position and the selection's position may have changed.
        @objc func viewportChanged() {
            // Bounds change during SwiftUI updates too, so report after this pass.
            DispatchQueue.main.async { [weak self] in
                self?.reportPassed()
                self?.reportSelection()
            }
        }

        /// The view's width changed, so the margins need resizing to keep the column the same width.
        @objc func frameChanged() {
            applyColumn()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            DispatchQueue.main.async { [weak self] in self?.reportSelection() }
        }

        /// Keeps the text in a centred column of `columnWidth`, with at least a small margin.
        func applyColumn() {
            guard let textView else { return }
            let side = max(24, (textView.frame.width - ArticleTextView.columnWidth) / 2)
            let inset = NSSize(width: side, height: 40)
            if textView.textContainerInset != inset {
                textView.textContainerInset = inset
            }
        }

        /// The paragraph the reader is on the way past. That is the one above the top of the view,
        /// or the last paragraph once the view is scrolled to the end.
        func reportPassed() {
            guard let textView, let layout, layout.count > 0 else { return }
            let visible = textView.visibleRect
            let atEnd = visible.minY > 4 && visible.maxY >= textView.bounds.maxY - 4
            if atEnd {
                parent.onPassed(layout.count - 1)
                return
            }
            let point = NSPoint(x: visible.midX, y: visible.minY + 2)
            let location = textView.characterIndexForInsertion(at: point)
            let reading = layout.paragraphIndex(at: location) ?? 0
            parent.onPassed(reading - 1)
        }

        /// Sends the current selection, with its position on screen unless the mouse is still down.
        func reportSelection() {
            guard let textView, let layout, let scroll = scrollView ?? textView.enclosingScrollView else { return }
            let range = textView.selectedRange()
            guard range.length > 0 else {
                parent.onSelect(nil)
                return
            }
            let text = (textView.string as NSString).substring(with: range)
            let dragging = NSEvent.pressedMouseButtons & 1 != 0
            let rect = dragging ? nil : TranscriptTextView.Coordinator.rect(for: range, in: textView, scroll: scroll)
            let paragraph = layout.paragraphIndex(at: range.location) ?? 0
            parent.onSelect(ArticleSelection(text: text, paragraph: paragraph, rect: rect))
        }

        func explainSelection() {
            _ = parent.onKey(.returnKey)
        }

        /// Scrolls so the paragraph's first line sits near the top of the view.
        func scroll(toParagraph index: Int) {
            guard let textView, let layout, let scroll = scrollView, layout.paragraphs.indices.contains(index),
                  let container = textView.textContainer, let manager = textView.layoutManager else { return }
            let location = layout.paragraphs[index].range.location
            let total = (textView.string as NSString).length
            let characters = NSRange(location: location, length: min(1, max(0, total - location)))
            let glyphs = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
            manager.ensureLayout(forGlyphRange: glyphs)
            let rect = manager.boundingRect(forGlyphRange: glyphs, in: container)
            let y = max(0, rect.minY + textView.textContainerOrigin.y - 16)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
            reportPassed()
        }
    }
}
