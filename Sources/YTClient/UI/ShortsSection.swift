import SwiftUI

/// A grid of Shorts, shown under the regular videos. Tap to play.
struct ShortsSection: View {
    let shorts: [Video]

    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Shorts").font(Theme.titleFont(20))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 16, alignment: .top)], alignment: .leading, spacing: 18) {
                ForEach(shorts) { video in
                    ShortCard(video: video)
                        .onTapGesture(count: 2) { play(video) }
                        .contextMenu {
                            Button("Play") { play(video) }
                            Button("Open channel") {
                                model.route = .channel(ChannelRef(name: video.channel, id: video.channelID))
                            }
                            Divider()
                            SaveMenuItems(video: video)
                        }
                }
            }
        }
        .padding(.top, 16)
    }

    private func play(_ video: Video) {
        openWindow(value: PlaySession(title: video.title, videos: [video]))
    }
}

private struct ShortCard: View {
    let video: Video

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Thumbnail(url: video.thumbnailURL, seconds: video.durationSeconds, width: 170)
            Text(video.title)
                .font(.system(.subheadline, design: .serif).weight(.semibold))
                .lineLimit(2)
            Text(video.channel)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}
