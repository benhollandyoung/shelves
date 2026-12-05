import SwiftUI

/// The start screen. Deliberately not a feed: a search prompt, starters from your interests,
/// one resume card, your shelves, and this week at a glance. Nothing scrolls endlessly.
struct DeskView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @FocusState private var searchFocused: Bool
    @AppStorage("browseLanguage") private var browseLanguage = NativeLanguage.french.rawValue
    @AppStorage("showGoals") private var showGoals = false

    var body: some View {
        Group {
            if model.search.hasSearched {
                ResultsView()
            } else {
                deskHome
            }
        }
    }

    private var deskHome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                header
                searchPrompt
                starters
                browseSection
                if let last = model.lastSession { resumeCard(last) }
                shelves
                weekAtAGlance
                goalsCard
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 36)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in
            searchFocused = true
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("What are we learning?")
                .font(Theme.titleFont(40))
            Text("\(model.interests.enabled.count) interests tuned. Results favour them.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var searchPrompt: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(.secondary)
            TextField("A lecture, a language, a book…", text: Bindable(model.search).query)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($searchFocused)
                .onSubmit { run(model.search.query) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 15)
        .glassEffect(.regular, in: .capsule)
        .help("Search YouTube. Press Return to search.")
    }

    private var starters: some View {
        let items = model.interests.starters.prefix(5).map { (label: $0.label, query: $0.starterQuery) }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Start from your interests")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(items, id: \.query) { item in
                    Button { run(item.query) } label: {
                        Text(item.label).font(.callout.weight(.medium)).foregroundStyle(.primary)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
        }
    }

    /// Native content in one language, by kind: documentaries, vlogs, news and so on.
    private var browseSection: some View {
        let language = NativeLanguage(rawValue: browseLanguage) ?? .french
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Native content")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Language", selection: $browseLanguage) {
                    ForEach(NativeLanguage.allCases) { Text($0.name).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            HStack(spacing: 8) {
                ForEach(ContentCategory.allCases) { category in
                    Button {
                        browse(category, in: language)
                    } label: {
                        Text(category.label).font(.callout.weight(.medium)).foregroundStyle(.primary)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
        }
    }

    /// Searches for the category's word in the language, favouring videos in that language.
    private func browse(_ category: ContentCategory, in language: NativeLanguage) {
        var filters = SearchFilters(category: category.youTubeCategory, order: .relevance, recency: .any, length: .any, requireCaptions: false)
        filters.relevanceLanguage = language.code
        model.search.filters = filters
        Task { await model.search.search(category.term(in: language)) }
    }

    private func resumeCard(_ session: WatchSession) -> some View {
        let video = Video(id: session.videoID, title: session.title, channel: session.channel,
                          publishedAt: nil, durationSeconds: 0, viewCount: nil, categoryID: nil)
        return HStack(spacing: 18) {
            VStack {
                Button {
                    model.dismissResume(session)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .help("Hide this and forget where you stopped")
                Spacer()
            }
            Thumbnail(url: video.thumbnailURL, seconds: 0, width: 200)
            VStack(alignment: .leading, spacing: 6) {
                Text("Pick up where you left off")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                Text(session.title)
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .lineLimit(2)
                Button {
                    model.route = .channel(ChannelRef(name: session.channel, id: session.channelID))
                } label: {
                    Text(session.channel).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Open this channel")
                if let start = resumePoint(saved: model.playback.position(for: session.videoID), duration: 0) {
                    Text("Resumes at \(formatDuration(start))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.accent)
                }
            }
            Spacer()
            Button {
                openWindow(value: PlaySession(title: session.title, videos: [video], folderID: session.folderID))
            } label: {
                Label("Resume", systemImage: "play.fill")
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
        .padding(18)
        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.separator.opacity(0.5))
        }
    }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(text: "Shelves")
                Spacer()
                Button {
                    model.shelfEditor = .new(parent: nil)
                } label: {
                    Label("New shelf", systemImage: "plus")
                }
                .buttonStyle(.glass)
            }
            if model.library.children(of: nil).isEmpty {
                Text("No shelves yet. Create one for a topic, such as a course or a playlist, then save videos to it.")
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(model.library.children(of: nil)) { folder in
                        Button {
                            model.route = .folder(folder.id)
                        } label: {
                            FolderSpine(folder: folder, subshelfCount: model.library.children(of: folder.id).count)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { ShelfMenuItems(folder: folder) }
                        .draggableShelf(folder.id)
                        .shelfDropTarget(parent: nil, before: folder.id, nestInto: folder.id)
                        .help("Open \(folder.name)")
                    }
                    Color.clear
                        .frame(width: 40, height: 186)
                        .shelfDropTarget(parent: nil, before: nil)
                }
                .padding(.vertical, 12)
                .padding(.trailing, 8)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var weekAtAGlance: some View {
        let review = model.review(containing: Date())
        return Button {
            model.route = .review
        } label: {
            HStack(spacing: 16) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.title2)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("This week").font(.headline)
                    Text(review.totalSeconds == 0
                         ? "Nothing watched yet."
                         : "\(formatMinutes(review.totalSeconds)) watched · \(Int(review.interestCoverage * 100))% on your interests")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(18)
            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.separator.opacity(0.5))
            }
        }
        .buttonStyle(.plain)
    }

    /// Only shown when the Settings toggle is on and at least one goal is set.
    @ViewBuilder
    private var goalsCard: some View {
        if showGoals {
            let rows = GoalMath.progress(goals: model.goals.goals, review: model.review(containing: Date()), interests: model.interests)
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Goals this week")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                    ForEach(rows) { row in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(row.label)
                                Spacer()
                                Text("\(GoalMath.formatMinutes(row.watchedMinutes)) of \(GoalMath.formatMinutes(row.goalMinutes))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            ProgressView(value: row.fraction)
                                .tint(Theme.accent)
                        }
                    }
                }
                .padding(18)
                .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.separator.opacity(0.5))
                }
            }
        }
    }

    private func run(_ text: String) {
        Task { await model.search.search(text) }
    }
}
