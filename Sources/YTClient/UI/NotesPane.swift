import SwiftUI
import AppKit
import UniformTypeIdentifiers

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
                Button { exportNote() } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .controlSize(.small)
                .help("Save this note as a Markdown file for Obsidian")
                .disabled(model.annotations.note(for: video.id).isEmpty && editing == nil)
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

    /// Saves any block being edited, then asks where to write the note as Markdown.
    private func exportNote() {
        if editing != nil { switchTo(nil) }
        let text = model.annotations.note(for: video.id)
        let document = NoteExport.markdown(
            videoID: video.id,
            source: NoteSource(title: video.title, channel: video.channel),
            note: text,
            exportedOn: Date(),
            calendar: .current
        )

        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = NoteExport.safeFileName(video.title, fallback: video.id) + ".md"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try document.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NoteExportActions.report(title: "The note could not be saved", message: error.localizedDescription)
        }
    }
}
