import SwiftUI

/// Left-hand transcript. Lines with a timestamp seek the player when clicked.
/// The line being spoken is highlighted and scrolled into view as playback moves on.
struct TranscriptPane: View {
    let video: Video
    /// Playback time from the player window, in seconds.
    let currentTime: Double
    let onSeek: (Int) -> Void

    @Environment(AppModel.self) private var model
    @State private var showingEditor = false
    /// When the user last scrolled by hand. Auto-follow waits a few seconds after that, so reading is not interrupted.
    @State private var lastUserScroll = Date.distantPast

    var body: some View {
        let lines = model.annotations.transcript(for: video.id)
        let active = activeLineIndex(in: lines, at: currentTime)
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
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                                TranscriptRow(line: line, isActive: index == active, onSeek: onSeek)
                                    .id(index)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .onScrollPhaseChange { _, newPhase in
                        if newPhase == .interacting || newPhase == .decelerating {
                            lastUserScroll = Date()
                        }
                    }
                    .onChange(of: active) { _, newActive in
                        // Scroll only when the active line changes, and not while the reader is scrolling by hand.
                        guard let newActive, Date().timeIntervalSince(lastUserScroll) > 4 else { return }
                        withAnimation { proxy.scrollTo(newActive, anchor: .center) }
                    }
                    .onAppear {
                        if let active { proxy.scrollTo(active, anchor: .center) }
                    }
                }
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
    let isActive: Bool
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
                .font(.callout.weight(isActive ? .bold : .regular))
                .foregroundStyle(isActive ? Theme.accent : .primary)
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
