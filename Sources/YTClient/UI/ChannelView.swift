import SwiftUI

/// A channel's latest uploads. Opens by channel ID when known, otherwise by name.
struct ChannelView: View {
    let channel: ChannelRef

    @Environment(AppModel.self) private var model
    @State private var videos: [Video] = []
    @State private var channelID: String?
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
        }
        .navigationTitle(channel.name)
        .task(id: channel) { await load() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(String(channel.name.prefix(1)).uppercased())
                .font(Theme.titleFont(30))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Theme.accent.gradient, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(channel.name)
                    .font(Theme.titleFont(28))
                    .lineLimit(2)
                Text("Latest uploads")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Hide Shorts", isOn: Bindable(model.search).filters.hideShorts)
                .toggleStyle(.button)
            if let url = channelID.flatMap({ URL(string: "https://www.youtube.com/channel/\($0)") }) {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Label("Open on YouTube", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(.glass)
            }
        }
        .padding(24)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView("Loading channel…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            ContentUnavailableView {
                Label("Couldn't load this channel", systemImage: "exclamationmark.triangle")
            } description: {
                Text(errorMessage)
            }
        } else if videos.isEmpty {
            ContentUnavailableView("No uploads found", systemImage: "play.rectangle.on.rectangle")
        } else {
            ScrollView {
                let split = ShortsSplit.visible(videos, hideShorts: model.search.filters.hideShorts)
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(split.videos) { video in
                        VideoRow(video: video)
                            .padding(.horizontal, 24)
                        Divider().padding(.leading, 200)
                    }
                    if !split.shorts.isEmpty {
                        ShortsSection(shorts: split.shorts)
                            .padding(.horizontal, 24)
                    }
                }
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            // Channels seen before IDs were recorded are looked up by name first.
            let id: String
            if let known = channel.id {
                id = known
            } else {
                guard let found = try await YouTubeAPI(apiKey: model.apiKey, quota: model.quota).findChannelID(named: channel.name) else {
                    videos = []
                    errorMessage = "No channel called “\(channel.name)” was found."
                    return
                }
                id = found
            }
            channelID = id
            var filters = SearchFilters(category: .any, order: .date, recency: .any, length: .any, requireCaptions: false)
            filters.channelID = id
            videos = try await YouTubeAPI(apiKey: model.apiKey, quota: model.quota).search("", filters: filters)
        } catch {
            videos = []
            errorMessage = error.localizedDescription
        }
    }
}
