import SwiftUI

/// Left-hand transcript. Lines with a timestamp seek the player when clicked.
struct TranscriptPane: View {
    let video: Video
    let onSeek: (Int) -> Void

    @Environment(AppModel.self) private var model
    @State private var showingEditor = false

    var body: some View {
        let lines = model.annotations.transcript(for: video.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Transcript").font(Theme.titleFont(18))
                Spacer()
                if !lines.isEmpty {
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
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            TranscriptRow(line: line, onSeek: onSeek)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(maxHeight: .infinity)
        .background(.background.opacity(0.5))
        .sheet(isPresented: $showingEditor) {
            TranscriptEditorSheet(video: video)
        }
    }
}

private struct TranscriptRow: View {
    let line: TranscriptLine
    let onSeek: (Int) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let start = line.start {
                Button {
                    onSeek(start)
                } label: {
                    Text(formatDuration(start))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .help("Jump to this line")
                .frame(width: 58, alignment: .leading)
            }
            Text(line.text)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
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

/// Right-hand notes. Blocks render as formatted text. Click one to edit its Markdown in place.
/// Click elsewhere or press Esc to render it again. Click the space below to add a block.
struct NotesPane: View {
    let video: Video

    @Environment(AppModel.self) private var model
    @State private var doc = MarkdownDocument(leadingBlanks: 0, chunks: [])
    @State private var editing: Int?
    @State private var draft = ""
    @State private var hovered: Int?
    @FocusState private var focused: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Notes").font(Theme.titleFont(18))
                Spacer()
                Text(editing == nil ? "Double-click to edit" : "Esc to finish")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(doc.chunks.enumerated()), id: \.offset) { index, chunk in
                        if editing == index {
                            editor
                        } else {
                            // Single clicks belong to links. Edit with a double-click or the pencil.
                            MarkdownView(source: chunk.raw)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { switchTo(index) }
                                .overlay(alignment: .topTrailing) {
                                    if hovered == index {
                                        Button { switchTo(index) } label: {
                                            Image(systemName: "pencil")
                                        }
                                        .buttonStyle(.glass)
                                        .controlSize(.small)
                                        .help("Edit this block")
                                    }
                                }
                                .onHover { inside in
                                    if inside { hovered = index } else if hovered == index { hovered = nil }
                                }
                        }
                    }
                    addArea
                }
                .environment(\.openURL, NoteLinks.handler(model: model) { openWindow(id: "main") })
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxHeight: .infinity)
        .onAppear { doc = MarkdownDocument.parse(model.annotations.note(for: video.id)) }
    }

    private var editor: some View {
        TextEditor(text: $draft)
            .font(.system(.body, design: .monospaced))
            .scrollContentBackground(.hidden)
            .frame(minHeight: 60)
            .padding(8)
            .background(Theme.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .focused($focused)
            .onExitCommand { switchTo(nil) }
    }

    private var addArea: some View {
        VStack(alignment: .leading, spacing: 6) {
            if doc.chunks.isEmpty {
                Text("Click here to start writing.")
                    .foregroundStyle(.secondary)
            }
            Color.clear
                .frame(height: doc.chunks.isEmpty ? 60 : 36)
                .contentShape(Rectangle())
                .onTapGesture { addBlock() }
        }
    }

    private func addBlock() {
        switchTo(nil)
        let index = doc.appendBlock()
        save()
        switchTo(index)
    }

    /// Saves the block being edited, then opens `target` (or nothing). Keeps indices right when an
    /// emptied block is removed above the target.
    private func switchTo(_ target: Int?) {
        var next = target
        if let current = editing {
            let before = doc.chunks.count
            doc.setRaw(draft, at: current)
            save()
            if doc.chunks.count < before, let t = next, t > current {
                next = t - 1
            }
        }
        editing = next
        if let n = next, doc.chunks.indices.contains(n) {
            draft = doc.chunks[n].raw
            focused = true
        }
    }

    private func save() {
        model.annotations.setNote(doc.text(), for: video.id)
    }
}
