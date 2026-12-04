import SwiftUI

/// One shelf: its place in the hierarchy, its subshelves, and the videos saved directly on it.
struct FolderDetailView: View {
    let folderID: Folder.ID
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let folder = model.library.folder(folderID) {
            VStack(alignment: .leading, spacing: 0) {
                header(folder)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        subshelves(folder)
                        DocumentsSection(folder: folder)
                        videos(folder)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        } else {
            ContentUnavailableView("This shelf was removed", systemImage: "folder.badge.questionmark")
        }
    }

    private func header(_ folder: Folder) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            breadcrumb(folder)
            HStack(alignment: .center, spacing: 18) {
                Image(systemName: folder.symbol)
                    .font(.system(size: 36, weight: .regular))
                    .foregroundStyle(folder.color.swatch)
                    .frame(width: 92, height: 92)
                    .background(folder.color.swatch.opacity(0.14), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    Text(folder.name)
                        .font(.system(.largeTitle, design: .serif).weight(.semibold))
                        .lineLimit(2)
                    Text(summary(folder))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                playMenu(folder)
                Menu {
                    ShelfMenuItems(folder: folder)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .fixedSize()
                .help("Shelf options")
            }
        }
        .padding(24)
    }

    private func breadcrumb(_ folder: Folder) -> some View {
        let path = model.library.breadcrumb(to: folder.id)
        return HStack(spacing: 6) {
            Button {
                model.route = .desk
            } label: {
                Label("Desk", systemImage: "books.vertical")
            }
            .buttonStyle(.plain)
            ForEach(path) { step in
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                if step.id == folder.id {
                    Text(step.name).font(.callout.weight(.medium))
                } else {
                    Button(step.name) { model.route = .folder(step.id) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private func summary(_ folder: Folder) -> String {
        let own = folder.videos.count
        let subs = model.library.children(of: folder.id).count
        let total = model.library.videos(in: folder.id, includeSubshelves: true).count
        var parts = ["\(own) saved here"]
        if subs > 0 { parts.append("\(subs) subshelf\(subs == 1 ? "" : "ves")") }
        if total != own { parts.append("\(total) in total") }
        return parts.joined(separator: " · ")
    }

    private func playMenu(_ folder: Folder) -> some View {
        let hasOwn = !folder.videos.isEmpty
        let withSubs = model.library.videos(in: folder.id, includeSubshelves: true)
        return Menu {
            Button("Play this shelf") {
                openWindow(value: PlaySession(title: folder.name, videos: folder.videos, folderID: folder.id))
            }
            .disabled(!hasOwn)
            Button("Play with subshelves (\(withSubs.count))") {
                openWindow(value: PlaySession(title: folder.name, videos: withSubs, folderID: folder.id))
            }
            .disabled(withSubs.isEmpty)
        } label: {
            Label("Play", systemImage: "play.fill")
        } primaryAction: {
            openWindow(value: PlaySession(title: folder.name, videos: withSubs, folderID: folder.id))
        }
        .menuStyle(.button)
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .fixedSize()
        .disabled(withSubs.isEmpty)
        .help("Play as one queue. Hold the arrow for options.")
    }

    private func subshelves(_ folder: Folder) -> some View {
        let subs = model.library.children(of: folder.id)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(text: "Subshelves")
                Spacer()
                Button {
                    model.shelfEditor = .new(parent: folder.id)
                } label: {
                    Label("New subshelf", systemImage: "plus")
                }
                .buttonStyle(.glass)
            }
            if subs.isEmpty {
                Text("Split this shelf into topics, such as “A1 vocabulary” and “Listening”.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(subs) { sub in
                            Button {
                                model.route = .folder(sub.id)
                            } label: {
                                FolderSpine(folder: sub, compact: true,
                                            subshelfCount: model.library.children(of: sub.id).count)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { ShelfMenuItems(folder: sub) }
                            .draggableShelf(sub.id)
                            .shelfDropTarget(parent: folder.id, before: sub.id, nestInto: sub.id)
                        }
                        Color.clear
                            .frame(width: 40, height: 150)
                            .shelfDropTarget(parent: folder.id, before: nil)
                    }
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func videos(_ folder: Folder) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Saved here")
            if folder.videos.isEmpty {
                Text("Nothing saved directly on this shelf. Use the bookmark on any result.")
                    .foregroundStyle(.secondary)
            } else {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(folder.videos) { video in
                        VideoRow(video: video) {
                            model.library.remove(video.id, from: folder.id)
                        }
                        .padding(.horizontal, 4)
                        Divider().padding(.leading, 200)
                    }
                }
            }
        }
    }
}
