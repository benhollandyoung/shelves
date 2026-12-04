import SwiftUI

/// What the explanation card is showing.
private enum Explanation: Equatable {
    case none
    case loading(phrase: String)
    case result(phrase: String, text: String, saved: Bool)
    case failed(phrase: String, message: String)
}

/// Left-hand transcript. Drag to select words and ask for an explanation. Timestamps seek the player.
/// The line being spoken is highlighted and followed as playback moves on.
struct TranscriptPane: View {
    let video: Video
    /// Playback time from the player window, in seconds.
    let currentTime: Double
    let onSeek: (Int) -> Void

    @Environment(AppModel.self) private var model
    @AppStorage("geminiModel") private var geminiModel = GeminiClient.defaultModel
    @AppStorage("explainLanguageMode") private var explainLanguageMode = ExplainLanguageMode.english
    @State private var showingEditor = false
    @State private var selection = ""
    @State private var selectionLine: Int?
    @State private var explanation: Explanation = .none
    /// Bumped for each request, so a slow answer can't replace a newer one.
    @State private var requestID = 0
    /// The phrase whose flashcard was last made, so the button can say so.
    @State private var flashcardPhrase: String?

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
                        .disabled(selection.trimmingCharacters(in: .whitespaces).isEmpty)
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
                    onExplain: { text, line in
                        selection = text
                        selectionLine = line
                        explain(lines: lines)
                    },
                    onSelect: { text, line in
                        selection = text
                        selectionLine = line
                    }
                )
            }
            if explanation != .none {
                Divider()
                ExplanationCard(
                    explanation: explanation,
                    flashcardMade: flashcardPhrase == phraseOf(explanation),
                    onSave: saveWord,
                    onMakeFlashcard: { makeFlashcard(lines: lines) },
                    onClose: { explanation = .none }
                )
            }
        }
        .frame(maxHeight: .infinity)
        .background(.background.opacity(0.5))
        .sheet(isPresented: $showingEditor) {
            TranscriptEditorSheet(video: video)
        }
    }

    private func explain(lines: [TranscriptLine]) {
        let phrase = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phrase.isEmpty else { return }
        requestID += 1
        let id = requestID
        explanation = .loading(phrase: phrase)
        let context = selectionLine.map { TranscriptContext.window(lines, around: $0) } ?? ""
        let client = GeminiClient(apiKey: model.geminiKey, model: geminiModel)
        let detected = LanguageDetector.detect(lines.map(\.text).joined(separator: " "))
        let language = ExplainLanguage.resolve(mode: explainLanguageMode, detected: detected)
        Task {
            do {
                let text = try await client.explain(selection: phrase, context: context, language: language)
                guard id == requestID else { return }
                explanation = .result(phrase: phrase, text: text, saved: false)
            } catch {
                guard id == requestID else { return }
                explanation = .failed(phrase: phrase, message: error.localizedDescription)
            }
        }
    }

    private func makeFlashcard(lines: [TranscriptLine]) {
        guard case .result(let phrase, let text, _) = explanation else { return }
        let language = LanguageDetector.detect(lines.map(\.text).joined(separator: " "))
        let topic = model.interests.bestMatch(title: video.title, channel: video.channel)?.label ?? "video"
        model.flashcards.add(Flashcard(
            front: phrase,
            back: text,
            language: language ?? "unknown",
            contentType: topic,
            source: video.title
        ))
        flashcardPhrase = phrase
    }

    private func phraseOf(_ explanation: Explanation) -> String? {
        switch explanation {
        case .none: nil
        case .loading(let p), .result(let p, _, _), .failed(let p, _): p
        }
    }

    private func saveWord() {
        guard case .result(let phrase, let text, _) = explanation else { return }
        model.vocabulary.add(phrase: phrase, explanation: text, videoID: video.id, videoTitle: video.title)
        explanation = .result(phrase: phrase, text: text, saved: true)
    }
}

/// The explanation under the transcript, with a button to keep the word in your vocabulary.
private struct ExplanationCard: View {
    let explanation: Explanation
    let flashcardMade: Bool
    let onSave: () -> Void
    let onMakeFlashcard: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(phrase)
                    .font(.system(.headline, design: .serif))
                    .lineLimit(2)
                Spacer()
                Button(action: onClose) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .help("Close")
            }
            switch explanation {
            case .none:
                EmptyView()
            case .loading:
                ProgressView("Asking Gemini…")
                    .controlSize(.small)
            case .result(_, let text, let saved):
                ScrollView {
                    Text(text)
                        .font(.callout)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 180)
                HStack {
                    Spacer()
                    if flashcardMade {
                        Label("Flashcard added", systemImage: "rectangle.stack.badge.plus")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Make Flashcard", action: onMakeFlashcard)
                            .buttonStyle(.glass)
                            .controlSize(.small)
                    }
                    if saved {
                        Label("Saved to vocabulary", systemImage: "checkmark")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Save to vocabulary", action: onSave)
                            .buttonStyle(.glass)
                            .controlSize(.small)
                    }
                }
            case .failed(_, let message):
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
    }

    private var phrase: String {
        switch explanation {
        case .none: ""
        case .loading(let p), .result(let p, _, _), .failed(let p, _): p
        }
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
