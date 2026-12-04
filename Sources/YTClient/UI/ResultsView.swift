import SwiftUI

struct ResultsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let search = model.search
        VStack(spacing: 0) {
            header
            Divider()
            content(search)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Button {
                model.search.closeResults()
            } label: {
                Label("Desk", systemImage: "chevron.left")
            }
            .buttonStyle(.glass)

            Text("“\(model.search.query)”")
                .font(Theme.titleFont(22))
                .lineLimit(1)

            Spacer()

            FilterBar()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private func content(_ search: SearchModel) -> some View {
        if search.isLoading {
            ProgressView("Searching…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = search.errorMessage {
            ContentUnavailableView {
                Label("Search didn't work", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Open Settings") { }
                    .buttonStyle(.glass)
                    .disabled(true)
                    .help("Add a YouTube API key in Settings (⌘,)")
            }
        } else if search.results.isEmpty {
            ContentUnavailableView(
                "Nothing matched",
                systemImage: "questionmark.circle",
                description: Text("Try loosening the length or captions filter.")
            )
        } else {
            ScrollView {
                let split = ShortsSplit.visible(search.results, hideShorts: search.filters.hideShorts)
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(split.videos) { video in
                        VideoRow(video: video, interest: search.interest(for: video))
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
}

struct FilterBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let search = Bindable(model.search)
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                Picker("Category", selection: search.filters.category) {
                    ForEach(Category.allCases) { Text($0.label).tag($0) }
                }
                Picker("Length", selection: search.filters.length) {
                    ForEach(Length.allCases) { Text($0.label).tag($0) }
                }
                Picker("Sort", selection: search.filters.order) {
                    ForEach(Order.allCases) { Text($0.label).tag($0) }
                }
                Picker("Recency", selection: search.filters.recency) {
                    ForEach(Recency.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Captions", isOn: search.filters.requireCaptions)
                    .toggleStyle(.button)
                Toggle("Hide Shorts", isOn: search.filters.hideShorts)
                    .toggleStyle(.button)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .controlSize(.small)
        }
    }
}
