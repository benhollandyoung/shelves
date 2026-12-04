import SwiftUI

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
