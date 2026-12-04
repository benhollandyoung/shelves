import SwiftUI
import AppKit

/// Selectable transcript. Drag across words to select them. Timestamps are links that seek.
/// The line being spoken is shaded, and followed unless the reader is scrolling by hand.
struct TranscriptTextView: NSViewRepresentable {
    let lines: [TranscriptLine]
    let activeIndex: Int?
    let onSeek: (Int) -> Void
    /// The selected text, and the line it starts on. Sent when the user asks to explain it.
    let onExplain: (String, Int?) -> Void
    /// The live selection, so the pane can enable its Explain button.
    let onSelect: (String, Int?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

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
        textView.explainHandler = { [weak coordinator = context.coordinator] in coordinator?.explainSelection() }
        context.coordinator.textView = textView
        scroll.documentView = textView

        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.userScrolled),
            name: NSScrollView.didLiveScrollNotification,
            object: scroll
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

        init(parent: TranscriptTextView) {
            self.parent = parent
        }

        @objc func userScrolled() {
            lastUserScroll = Date()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView, let layout else { return }
            let range = textView.selectedRange()
            let text = range.length > 0 ? (textView.string as NSString).substring(with: range) : ""
            parent.onSelect(text, layout.lineIndices(in: range).first)
        }

        func explainSelection() {
            guard let textView, let layout else { return }
            let range = textView.selectedRange()
            guard range.length > 0 else { return }
            let text = (textView.string as NSString).substring(with: range)
            parent.onExplain(text, layout.lineIndices(in: range).first)
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = link as? URL, url.scheme == "seek", let seconds = Int(url.host ?? "") else { return false }
            parent.onSeek(seconds)
            return true
        }
    }
}

/// A text view that adds "Explain Selection" to its context menu.
final class ExplainingTextView: NSTextView {
    var explainHandler: (() -> Void)?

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

    @objc private func explainSelection() {
        explainHandler?()
    }
}
