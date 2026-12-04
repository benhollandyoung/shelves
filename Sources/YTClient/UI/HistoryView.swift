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
            Thumbnail(url: video.thumbnailURL, seconds: 0, width: 132)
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
                openWindow(value: PlaySession(title: entry.title, videos: [video]))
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
            Button("Play again") { openWindow(value: PlaySession(title: entry.title, videos: [video])) }
            Divider()
            Button("Remove from history", role: .destructive) {
                model.viewing.removeHistory(videoID: entry.videoID, onDayOf: day)
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
