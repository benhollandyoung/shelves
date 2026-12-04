import SwiftUI

/// A phrase to explain, with the words around it. Built when the user asks, so the popover keeps
/// the phrase it was opened with even if the selection moves on.
struct ExplainRequest: Identifiable {
    let id: Int
    let phrase: String
    let contextText: String
    /// The detected language of the source text, or nil when it can't be told.
    let language: String?
}

/// The explanation popover: the phrase, Gemini's explanation, and what to do with it.
/// Shared by the transcript and, later, the document readers. It makes the Gemini call itself.
/// The phrase and explanation are editable, and the save callbacks receive the edited text.
struct SelectionExplainer: View {
    let phrase: String
    let contextText: String
    /// The language of the source text, or nil. Explanations are written in English unless the
    /// user chose the video's own language in Settings.
    let language: String?
    /// Commands from the host, such as F and S pressed while the transcript has focus. Cleared once run.
    @Binding var command: ExplainAction?
    let onSaveFlashcard: (String, String) -> Void
    let onSaveVocabulary: (String, String) -> Void
    let onClose: () -> Void

    @Environment(AppModel.self) private var model
    @AppStorage("geminiModel") private var geminiModel = GeminiClient.defaultModel
    @AppStorage("explainLanguageMode") private var explainLanguageMode = ExplainLanguageMode.english

    private enum Phase: Equatable {
        case loading
        case noKey
        case ready
        case failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var front: String
    @State private var back = ""
    /// Bumped to ask Gemini again.
    @State private var attempt = 0
    /// The card text as it was last saved. Changing the text allows saving it again.
    @State private var savedFlashcard: String?
    @State private var savedVocabulary: String?
    @FocusState private var focused: Bool

    init(
        phrase: String,
        contextText: String,
        language: String?,
        command: Binding<ExplainAction?> = .constant(nil),
        onSaveFlashcard: @escaping (String, String) -> Void,
        onSaveVocabulary: @escaping (String, String) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.phrase = phrase
        self.contextText = contextText
        self.language = language
        _command = command
        self.onSaveFlashcard = onSaveFlashcard
        self.onSaveVocabulary = onSaveVocabulary
        self.onClose = onClose
        _front = State(initialValue: phrase)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Phrase", text: $front, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(.title3, design: .serif).weight(.semibold))
                .lineLimit(1...3)
            if PhraseCheck.isLong(phrase) {
                Text("This is a long selection. A shorter phrase usually gets a clearer explanation.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content
            if phase == .ready {
                actions
            }
            Text("Return explains the selection · F flashcard · S vocabulary · Esc closes")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(width: 340, alignment: .leading)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(characters: CharacterSet(charactersIn: "fFsS"), phases: .down) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            switch ExplainShortcut.action(for: .character(press.characters.first ?? " "), hasSelection: true, popoverOpen: true) {
            case .makeFlashcard: makeFlashcard()
            case .saveVocabulary: saveVocabulary()
            default: return .ignored
            }
            return .handled
        }
        .onExitCommand(perform: onClose)
        .onChange(of: command) { _, new in
            guard let new else { return }
            command = nil
            switch new {
            case .makeFlashcard: makeFlashcard()
            case .saveVocabulary: saveVocabulary()
            case .explain, .close: break
            }
        }
        .task(id: attempt) { await explain() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            ProgressView("Asking Gemini…")
                .controlSize(.small)
        case .noKey:
            VStack(alignment: .leading, spacing: 6) {
                Text("Explanations use your own Gemini key.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                SettingsLink {
                    Text("Add a Gemini key in Settings")
                }
            }
        case .ready:
            TextEditor(text: $back)
                .font(.callout)
                .scrollContentBackground(.hidden)
                .frame(height: 170)
                .padding(6)
                .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator)
                }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try again") { attempt += 1 }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
    }

    private var actions: some View {
        let card = ExplainCardText.cleaned(front: front, back: back)
        let key = card.map { "\($0.front)\u{1F}\($0.back)" }
        let flashcardAdded = key != nil && key == savedFlashcard
        let vocabularySaved = key != nil && key == savedVocabulary
        return HStack(spacing: 8) {
            Spacer()
            if flashcardAdded {
                Label("Flashcard added · \(model.flashcards.cards.count) waiting", systemImage: "rectangle.stack.badge.plus")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button("Make Flashcard") { makeFlashcard() }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .disabled(card == nil)
            }
            if vocabularySaved {
                Label("Saved to vocabulary", systemImage: "checkmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button("Save to vocabulary") { saveVocabulary() }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .disabled(card == nil)
            }
        }
    }

    private func makeFlashcard() {
        guard phase == .ready, let card = ExplainCardText.cleaned(front: front, back: back) else { return }
        onSaveFlashcard(card.front, card.back)
        savedFlashcard = "\(card.front)\u{1F}\(card.back)"
    }

    private func saveVocabulary() {
        guard phase == .ready, let card = ExplainCardText.cleaned(front: front, back: back) else { return }
        onSaveVocabulary(card.front, card.back)
        savedVocabulary = "\(card.front)\u{1F}\(card.back)"
    }

    /// Asks Gemini for the explanation. Does nothing without a key: the card says how to add one.
    private func explain() async {
        let key = model.geminiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            phase = .noKey
            return
        }
        phase = .loading
        let target = ExplainLanguage.resolve(mode: explainLanguageMode, detected: language)
        let client = GeminiClient(apiKey: key, model: geminiModel)
        do {
            let text = try await client.explain(selection: phrase, context: contextText, language: target)
            back = text
            phase = .ready
        } catch is CancellationError {
            return
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
