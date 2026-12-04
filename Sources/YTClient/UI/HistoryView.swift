import SwiftUI

/// Everything you've watched, by day, latest first. Play again, or remove an entry.
struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""
    @State private var confirmClear = false

    var body: some View {
        let days = visibleDays
        Group {
            if model.viewing.data.sessions.isEmpty {
                ContentUnavailableView(
                    "Nothing watched yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Videos you play appear here, grouped by day.")
                )
            } else if days.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    ForEach(days) { day in
                        Section {
                            ForEach(day.entries) { entry in
                                row(entry, on: day.day)
                            }
                        } header: {
                            Text(dayTitle(day.day))
                                .font(Theme.titleFont(16))
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("History")
        .searchable(text: $query, prompt: "Filter history")
        .toolbar {
            ToolbarItem {
                Button(role: .destructive) {
                    confirmClear = true
                } label: {
                    Label("Clear history", systemImage: "trash")
                }
                .disabled(model.viewing.data.sessions.isEmpty)
                .help("Clear all watch history")
            }
        }
        .confirmationDialog("Clear all watch history?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) { model.viewing.clearHistory() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This removes every watched entry. Shelves, notes, transcripts and weekly reflections are kept.")
        }
    }

    /// Days with the search applied. Days left empty by the filter are dropped.
    private var visibleDays: [HistoryDay] {
        let all = WatchHistory.days(from: model.viewing.data.sessions)
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.compactMap { day in
            let kept = day.entries.filter {
                $0.title.localizedCaseInsensitiveContains(q) || $0.channel.localizedCaseInsensitiveContains(q)
            }
            return kept.isEmpty ? nil : HistoryDay(day: day.day, entries: kept)
        }
    }

    private func row(_ entry: HistoryEntry, on day: Date) -> some View {
        let video = Video(id: entry.videoID, title: entry.title, channel: entry.channel,
                          publishedAt: nil, durationSeconds: 0, viewCount: nil, categoryID: nil)
        return HStack(spacing: 14) {
            if let kind = entry.documentKind {
                Image(systemName: kind == .pdf ? "doc.richtext" : "newspaper")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 132, height: 74)
                    .background(Theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Thumbnail(url: video.thumbnailURL, seconds: 0, width: 132)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title)
                    .font(.system(.headline, design: .serif))
                    .lineLimit(2)
                Text(entry.channel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Watched \(entry.seconds < 60 ? "under a minute" : formatMinutes(entry.seconds)) · \(entry.lastWatched.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button {
                open(entry, video: video)
            } label: {
                Label("Play", systemImage: "play.fill")
            }
            .buttonStyle(.glass)
            .labelStyle(.iconOnly)
            .help("Play again. Resumes where you stopped.")
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Open channel") {
                model.route = .channel(ChannelRef(name: entry.channel, id: entry.channelID))
            }
            Button(entry.documentKind == nil ? "Play again" : "Open again") { open(entry, video: video) }
            Divider()
            Button("Remove from history", role: .destructive) {
                model.viewing.removeHistory(videoID: entry.videoID, onDayOf: day)
            }
        }
    }

    /// Reading entries reopen in the reader. Videos reopen in the player, resuming where they stopped.
    private func open(_ entry: HistoryEntry, video: Video) {
        if entry.documentKind != nil {
            guard let id = UUID(uuidString: entry.videoID) else { return }
            openWindow(value: ReaderRef(documentID: id, folderID: nil))
        } else {
            openWindow(value: PlaySession(title: entry.title, videos: [video]))
        }
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
