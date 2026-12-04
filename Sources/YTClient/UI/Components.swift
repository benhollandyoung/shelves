import SwiftUI

struct Thumbnail: View {
    let url: URL
    let seconds: Int
    var width: CGFloat = 168

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            Rectangle().fill(.quaternary)
        }
        .frame(width: width, height: width * 9 / 16)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            if seconds > 0 {
                Text(formatDuration(seconds))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 5))
                    .padding(6)
            }
        }
    }
}

/// A video row for results and folder lists. Double-click or the Play button opens the player.
struct VideoRow: View {
    let video: Video
    var interest: Interest?
    var onRemove: (() -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Thumbnail(url: video.thumbnailURL, seconds: video.durationSeconds)
            VStack(alignment: .leading, spacing: 5) {
                Text(video.title)
                    .font(.system(.headline, design: .serif))
                    .lineLimit(2)
                Button {
                    model.route = .channel(ChannelRef(name: video.channel, id: video.channelID))
                } label: {
                    Text(video.channel)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Open this channel")
                HStack(spacing: 8) {
                    if let interest {
                        Text(interest.label)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Theme.accent.opacity(0.14), in: Capsule())
                            .foregroundStyle(Theme.accent)
                    }
                    if !meta.isEmpty {
                        Text(meta).font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
            Spacer(minLength: 12)
            SaveMenu(video: video)
            Button {
                play()
            } label: {
                Label("Play", systemImage: "play.fill")
            }
            .buttonStyle(.glass)
            .labelStyle(.iconOnly)
            .help("Play in a new window")
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: play)
        .contextMenu {
            Button("Play", action: play)
            Button("Open channel") {
                model.route = .channel(ChannelRef(name: video.channel, id: video.channelID))
            }
            Divider()
            SaveMenuItems(video: video)
            Divider()
            Menu("Add channel to interest") {
                ForEach(model.interests.interests) { interest in
                    Button {
                        model.interests.addChannel(video.channel, to: interest.id)
                    } label: {
                        Label(interest.label, systemImage: interest.channels.contains { InterestProfile.sameChannel($0, video.channel) } ? "checkmark" : "person.crop.rectangle")
                    }
                    .disabled(interest.channels.contains { InterestProfile.sameChannel($0, video.channel) })
                }
                Divider()
                Button("New interest…") { model.interestEditor = .new }
            }
            if let onRemove {
                Divider()
                Button("Remove from shelf", role: .destructive, action: onRemove)
            }
        }
    }

    private func play() {
        openWindow(value: PlaySession(title: video.title, videos: [video]))
    }

    private var meta: String {
        var parts: [String] = []
        if let views = video.viewCount {
            parts.append(views.formatted(.number.notation(.compactName)) + " views")
        }
        if let date = video.publishedAt {
            parts.append(date.formatted(.relative(presentation: .named)))
        }
        if let start = resumePoint(saved: model.playback.position(for: video.id), duration: video.durationSeconds) {
            parts.append("Resume at \(formatDuration(start))")
        }
        return parts.joined(separator: " · ")
    }
}

struct SaveMenu: View {
    let video: Video
    @Environment(AppModel.self) private var model

    var body: some View {
        let saved = model.library.folderIDs(containing: video.id)
        Menu {
            SaveMenuItems(video: video)
        } label: {
            Image(systemName: saved.isEmpty ? "bookmark" : "bookmark.fill")
                .foregroundStyle(saved.isEmpty ? Color.secondary : Color.accentColor)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .help(saved.isEmpty ? "Save to a shelf" : "Saved to \(saved.count) shelf")
    }
}

/// The save menu mirrors the shelf tree. A shelf with subshelves opens as a submenu.
struct SaveMenuItems: View {
    let video: Video
    @Environment(AppModel.self) private var model

    var body: some View {
        let saved = model.library.folderIDs(containing: video.id)
        ForEach(model.library.children(of: nil)) { folder in
            ShelfSaveEntry(folder: folder, video: video, saved: saved)
        }
    }
}

/// One shelf in the save menu: a plain item, or a submenu when it has subshelves.
struct ShelfSaveEntry: View {
    let folder: Folder
    let video: Video
    let saved: Set<Folder.ID>
    @Environment(AppModel.self) private var model

    var body: some View {
        let subshelves = model.library.children(of: folder.id)
        if subshelves.isEmpty {
            saveButton(label: folder.name)
        } else {
            Menu {
                saveButton(label: "Save to \(folder.name)")
                Divider()
                ForEach(subshelves) { sub in
                    ShelfSaveEntry(folder: sub, video: video, saved: saved)
                }
            } label: {
                Label(folder.name, systemImage: folder.symbol)
            }
        }
    }

    private func saveButton(label: String) -> some View {
        let isSaved = saved.contains(folder.id)
        return Button {
            model.library.save(video, to: folder.id)
        } label: {
            Label(label, systemImage: isSaved ? "checkmark" : folder.symbol)
        }
        .disabled(isSaved)
    }
}

/// A book-spine shelf card. The signature element: folders look like they're on a shelf.
struct FolderSpine: View {
    let folder: Folder
    var compact = false
    var subshelfCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: folder.symbol)
                .font(.title3)
            Spacer(minLength: 0)
            Text(folder.name)
                .font(.system(.headline, design: .serif))
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            Text(caption)
                .font(.caption)
                .opacity(0.85)
        }
        .foregroundStyle(folder.color.ink)
        .padding(.leading, 16)
        .padding([.trailing, .top, .bottom], 14)
        .frame(width: compact ? 130 : 150, height: compact ? 160 : 186, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: [folder.color.swatch, folder.color.swatch.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(alignment: .leading) {
            // The spine's hinge: a darker band down the left edge.
            Rectangle().fill(.black.opacity(0.14)).frame(width: 7)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
    }

    private var caption: String {
        var parts = ["\(folder.videos.count) saved"]
        if subshelfCount > 0 { parts.append("\(subshelfCount) inside") }
        return parts.joined(separator: " · ")
    }
}

struct SectionTitle: View {
    let text: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text).font(Theme.titleFont(22))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
