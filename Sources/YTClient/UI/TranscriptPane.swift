import SwiftUI

/// Left-hand transcript. Drag to select words, then explain them. Timestamps seek the player.
/// The line being spoken is highlighted and followed as playback moves on.
struct TranscriptPane: View {
    let video: Video
    /// Playback time from the player window, in seconds.
    let currentTime: Double
    let onSeek: (Int) -> Void

    @Environment(AppModel.self) private var model
    @State private var showingEditor = false
    /// The live selection, and where it sits. Nil when nothing is selected.
    @State private var selection: TranscriptSelection?
    /// Where the popover points. Kept from the last explain, so it stays put while the popover is open.
    @State private var anchor: CGRect = .zero
    /// The explanation being shown in a popover beside the selection.
    @State private var request: ExplainRequest?
    @State private var requestCount = 0
    /// F or S, pressed while the transcript has focus, for the open explanation to act on.
    @State private var command: ExplainAction?

    var body: some View {
        let lines = model.annotations.transcript(for: video.id)
        let active = activeLineIndex(in: lines, at: currentTime)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Transcript").font(Theme.titleFont(18))
                Spacer()
                if !lines.isEmpty {
                    Button("Explain") { explain(lines: lines) }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .disabled(selectedPhrase == nil)
                        .help("Explain the selected words. Drag across words in the transcript to select them.")
                    Button("Edit") { showingEditor = true }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
            }
            .padding(12)
            Divider()
            if lines.isEmpty {
                ContentUnavailableView {
                    Label("No transcript yet", systemImage: "text.quote")
                } description: {
                    Text("On YouTube, open “Show transcript”, copy it, then paste it here. Timestamps become clickable.")
                } actions: {
                    Button("Paste transcript") { showingEditor = true }
                        .buttonStyle(.glassProminent)
                }
            } else {
                TranscriptTextView(
                    lines: lines,
                    activeIndex: active,
                    onSeek: onSeek,
                    onSelect: { selection = $0 },
                    onKey: { key in handleKey(key, lines: lines) },
                    onScroll: { request = nil }
                )
                .overlay(alignment: .topLeading) { explainBubble(lines: lines) }
                .overlay(alignment: .topLeading) { popoverAnchor }
            }
        }
        .frame(maxHeight: .infinity)
        .background(.background.opacity(0.5))
        .sheet(isPresented: $showingEditor) {
            TranscriptEditorSheet(video: video)
        }
    }

    /// The selected words, if there are any.
    private var selectedPhrase: String? {
        let phrase = selection?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return phrase.isEmpty ? nil : phrase
    }

    /// Return explains, Escape closes, and F and S act on an open explanation.
    private func handleKey(_ key: ExplainKey, lines: [TranscriptLine]) -> Bool {
        guard let action = ExplainShortcut.action(for: key, hasSelection: selectedPhrase != nil, popoverOpen: request != nil) else {
            return false
        }
        switch action {
        case .explain: explain(lines: lines)
        case .close: request = nil
        case .makeFlashcard, .saveVocabulary: command = action
        }
        return true
    }

    /// A small button just above the selection. Hidden while dragging, and while the explanation is open.
    @ViewBuilder
    private func explainBubble(lines: [TranscriptLine]) -> some View {
        if let rect = selection?.rect, selectedPhrase != nil, request == nil {
            // Above the selection, or below it when the selection is at the top of the view.
            let y = rect.minY >= 34 ? rect.minY - 30 : rect.maxY + 6
            Button {
                explain(lines: lines)
            } label: {
                Label("Explain", systemImage: "character.book.closed")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.small)
            .fixedSize()
            .offset(x: rect.minX, y: y)
            .help("Explain the selected words (Return)")
        }
    }

    /// A 1x1 view at the bottom of the selection, which the explanation popover points at.
    private var popoverAnchor: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .offset(x: anchor.midX, y: anchor.maxY)
            .popover(item: $request, arrowEdge: .top) { request in
                SelectionExplainer(
                    phrase: request.phrase,
                    contextText: request.contextText,
                    language: request.language,
                    command: $command,
                    onSaveFlashcard: { front, back in
                        makeFlashcard(front: front, back: back, language: request.language)
                    },
                    onSaveVocabulary: { front, back in
                        model.vocabulary.add(phrase: front, explanation: back, videoID: video.id, videoTitle: video.title)
                    },
                    onClose: { self.request = nil }
                )
            }
    }

    private func explain(lines: [TranscriptLine]) {
        guard let phrase = selectedPhrase, let selection else { return }
        requestCount += 1
        anchor = selection.rect ?? anchor
        let context = selection.line.map { TranscriptContext.window(lines, around: $0) } ?? ""
        request = ExplainRequest(
            id: requestCount,
            phrase: phrase,
            contextText: context,
            language: LanguageDetector.detect(lines.map(\.text).joined(separator: " "))
        )
    }

    private func makeFlashcard(front: String, back: String, language: String?) {
        let topic = model.interests.bestMatch(title: video.title, channel: video.channel)?.label ?? "video"
        model.flashcards.add(Flashcard(
            front: front,
            back: back,
            language: language ?? "unknown",
            contentType: topic,
            source: video.title
        ))
    }
}

private struct TranscriptEditorSheet: View {
    let video: Video

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    private var parsedCount: Int { TranscriptParser.parse(draft).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Paste transcript").font(Theme.titleFont(22))
            Text("Copy the transcript from YouTube’s “Show transcript” panel and paste it below. Lines with timestamps become clickable.")
                .font(.callout)
                .foregroundStyle(.secondary)
            TextEditor(text: $draft)
                .font(.system(.callout, design: .monospaced))
                .frame(minHeight: 240)
                .padding(8)
                .background(.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator)
                }
            HStack {
                Text(parsedCount == 0 ? "Nothing understood yet" : "\(parsedCount) lines ready")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if !model.annotations.transcript(for: video.id).isEmpty {
                    Button("Remove", role: .destructive) {
                        model.annotations.removeTranscript(for: video.id)
                        dismiss()
                    }
                }
                Button("Cancel") { dismiss() }
                Button("Save") {
                    model.annotations.setTranscript(raw: draft, for: video.id)
                    dismiss()
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(parsedCount == 0)
            }
        }
        .padding(24)
        .frame(width: 560)
        .onAppear {
            draft = model.annotations.transcript(for: video.id)
                .map { line in line.start.map { "\(formatDuration($0))\n\(line.text)" } ?? line.text }
                .joined(separator: "\n")
        }
    }
}
