import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationSplitView {
            Sidebar()
        } detail: {
            ZStack {
                AmbientBackground()
                detail
            }
        }
        .tint(Theme.accent)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    model.goBack()
                } label: {
                    Label("Back", systemImage: "chevron.backward")
                }
                .disabled(!model.canGoBack)
                .keyboardShortcut("[", modifiers: .command)
                .help("Back (⌘[)")
            }
        }
        .sheet(item: Bindable(model).interestEditor) { target in
            InterestEditorSheet(target: target)
                .environment(model)
        }
        .sheet(item: Bindable(model).shelfEditor) { target in
            ShelfEditorSheet(target: target)
                .environment(model)
        }
        .confirmationDialog(
            "Delete this shelf?",
            isPresented: Binding(
                get: { model.confirmDeleteShelf != nil },
                set: { if !$0 { model.confirmDeleteShelf = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let id = model.confirmDeleteShelf { model.deleteShelf(id) }
                model.confirmDeleteShelf = nil
            }
            Button("Cancel", role: .cancel) { model.confirmDeleteShelf = nil }
        } message: {
            if let id = model.confirmDeleteShelf {
                Text(model.deleteSummary(for: id))
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.route {
        case .desk: DeskView()
        case .folder(let id): FolderDetailView(folderID: id)
        case .review: ReviewView()
        case .history: HistoryView()
        case .channel(let channel): ChannelView(channel: channel)
        case .vocabulary: VocabularyView()
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.route) {
            Label("Desk", systemImage: "books.vertical")
                .tag(Route.desk)

            Section("Shelves") {
                OutlineGroup(model.library.tree(), children: \.children) { node in
                    Label {
                        Text(node.folder.name).lineLimit(1)
                    } icon: {
                        Image(systemName: node.folder.symbol).foregroundStyle(node.folder.color.swatch)
                    }
                    .badge(node.folder.videos.count)
                    .tag(Route.folder(node.id))
                    .contextMenu { ShelfMenuItems(folder: node.folder) }
                    .draggableShelf(node.id)
                    .shelfDropTarget(parent: node.folder.parentID, before: node.id, nestInto: node.id)
                }
            }

            Section("Reflect") {
                Label("Weekly review", systemImage: "chart.bar.xaxis")
                    .tag(Route.review)
                Label("History", systemImage: "clock.arrow.circlepath")
                    .tag(Route.history)
                Label("Vocabulary", systemImage: "character.book.closed")
                    .badge(model.flashcards.cards.count)
                    .tag(Route.vocabulary)
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 210, ideal: 250)
        .toolbar {
            ToolbarItem {
                Button {
                    model.shelfEditor = .new(parent: nil)
                } label: {
                    Label("New shelf", systemImage: "folder.badge.plus")
                }
                .help("New shelf")
            }
        }
    }
}
