import SwiftUI
import AppKit

/// The selected words, the line they start on, and where they sit in the transcript view.
struct TranscriptSelection: Equatable {
    let text: String
    let line: Int?
    /// Where the first line of the selection sits, in the view's top-left coordinates. Nil while the
    /// mouse is still dragging, and when the selection has scrolled out of view.
    let rect: CGRect?
}

/// Selectable transcript. Drag across words to select them. Timestamps are links that seek.
/// The line being spoken is shaded, and followed unless the reader is scrolling by hand.
struct TranscriptTextView: NSViewRepresentable {
    let lines: [TranscriptLine]
    let activeIndex: Int?
    let onSeek: (Int) -> Void
    /// Sent as the selection changes, and again when the mouse is released, with its position.
    let onSelect: (TranscriptSelection?) -> Void
    /// Keys the explain flow may use. Returns true when the key was handled.
    let onKey: (ExplainKey) -> Bool
    /// The reader scrolled by hand.
    let onScroll: () -> Void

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
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.delegate = context.coordinator
        textView.linkTextAttributes = [.foregroundColor: NSColor.controlAccentColor]
        let coordinator = context.coordinator
        textView.explainHandler = { [weak coordinator] in coordinator?.explainSelection() }
        textView.mouseUpHandler = { [weak coordinator] in coordinator?.reportSelection() }
        textView.keyHandler = { [weak coordinator] key in coordinator?.parent.onKey(key) ?? false }
        coordinator.textView = textView
        coordinator.scrollView = scroll
        scroll.documentView = textView

        NotificationCenter.default.addObserver(
            coordinator,
            selector: #selector(Coordinator.userScrolled),
            name: NSScrollView.didLiveScrollNotification,
            object: scroll
        )
        NotificationCenter.default.addObserver(
            coordinator,
            selector: #selector(Coordinator.viewportChanged),
            name: NSView.boundsDidChangeNotification,
            object: scroll.contentView
        )
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? ExplainingTextView else { return }
        let coordinator = context.coordinator
        coordinator.parent = self

        if coordinator.renderedLines != lines {
            let layout = TranscriptLayout(lines: lines)
            coordinator.layout = layout
            coordinator.renderedLines = lines
            coordinator.lastActive = nil
            textView.textStorage?.setAttributedString(Self.styled(layout))
        }
        guard let layout = coordinator.layout else { return }

        if activeIndex != coordinator.lastActive {
            let storage = textView.textStorage
            if let old = coordinator.lastActive, layout.lineRanges.indices.contains(old) {
                storage?.removeAttribute(.backgroundColor, range: layout.lineRanges[old])
            }
            if let new = activeIndex, layout.lineRanges.indices.contains(new) {
                storage?.addAttribute(.backgroundColor, value: NSColor.controlAccentColor.withAlphaComponent(0.16), range: layout.lineRanges[new])
                // Follow playback, but not while the reader is scrolling by hand.
                if Date().timeIntervalSince(coordinator.lastUserScroll) > 4 {
                    textView.scrollRangeToVisible(layout.lineRanges[new])
                }
            }
            coordinator.lastActive = activeIndex
        }
    }

    /// The transcript's text with its styling: timestamps as accent links, lines spaced apart.
    static func styled(_ layout: TranscriptLayout) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 10
        let body = NSMutableAttributedString(string: layout.string, attributes: [
            .font: NSFont.systemFont(ofSize: 14),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ])
        for (i, range) in layout.timeRanges.enumerated() {
            guard let range, let start = layout.lines[i].start else { continue }
            body.addAttributes([
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.controlAccentColor,
                .link: URL(string: "seek://\(start)")!,
            ], range: range)
        }
        return body
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TranscriptTextView
        var layout: TranscriptLayout?
        var renderedLines: [TranscriptLine] = []
        var lastActive: Int?
        var lastUserScroll = Date.distantPast
        weak var textView: NSTextView?
        weak var scrollView: NSScrollView?

        init(parent: TranscriptTextView) {
            self.parent = parent
        }

        @objc func userScrolled() {
            lastUserScroll = Date()
            parent.onScroll()
        }

        /// The view moved or scrolled, so the selection's position may have changed.
        @objc func viewportChanged() {
            // Bounds change during SwiftUI updates too (following playback), so report after this pass.
            DispatchQueue.main.async { [weak self] in self?.reportSelection() }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            DispatchQueue.main.async { [weak self] in self?.reportSelection() }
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
            let rect = dragging ? nil : Self.rect(for: range, in: textView, scroll: scroll)
            parent.onSelect(TranscriptSelection(text: text, line: layout.lineIndices(in: range).first, rect: rect))
        }

        /// Where the first line of a range sits in the scroll view, flipped to top-left origin.
        /// Nil when that line is scrolled out of view.
        static func rect(for range: NSRange, in textView: NSTextView, scroll: NSScrollView) -> CGRect? {
            let screen = textView.firstRect(forCharacterRange: range, actualRange: nil)
            guard let window = textView.window else { return nil }
            let inText = textView.convert(window.convertFromScreen(screen), from: nil)
            let inScroll = scroll.convert(inText, from: textView)
            guard scroll.contentView.frame.intersects(inScroll) else { return nil }
            let top = scroll.isFlipped ? inScroll.minY : scroll.bounds.height - inScroll.maxY
            return CGRect(x: inScroll.minX, y: top, width: inScroll.width, height: inScroll.height)
        }

        func explainSelection() {
            _ = parent.onKey(.returnKey)
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = link as? URL, url.scheme == "seek", let seconds = Int(url.host ?? "") else { return false }
            parent.onSeek(seconds)
            return true
        }
    }
}

/// A text view that adds "Explain Selection" to its context menu, and passes the explain keys up.
final class ExplainingTextView: NSTextView {
    var explainHandler: (() -> Void)?
    var keyHandler: ((ExplainKey) -> Bool)?
    var mouseUpHandler: (() -> Void)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        if selectedRange().length > 0 {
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
        explainHandler?()
    }
}
