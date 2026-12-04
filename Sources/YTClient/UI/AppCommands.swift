import SwiftUI
import AppKit

/// Notifications that menu commands send to views. Defined here so both sides agree on the names.
extension Notification.Name {
    /// Sent by ⌘F. The Desk listens and moves focus to its search field.
    static let focusSearch = Notification.Name("shelves.focusSearch")
}

/// The ⌘1–⌘3 screen shortcuts. The number is the shortcut's key.
enum NavigationShortcut: Int, CaseIterable {
    case desk = 1
    case weeklyReview = 2
    case history = 3

    var route: Route {
        switch self {
        case .desk: .desk
        case .weeklyReview: .review
        case .history: .history
        }
    }

    var title: String {
        switch self {
        case .desk: "Desk"
        case .weeklyReview: "Weekly Review"
        case .history: "History"
        }
    }
}

/// The app menu's commands. Takes the app model directly, since menu commands live outside the
/// window's view tree and cannot read the environment.
struct ShelvesCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Export All Notes…") {
                NoteExportActions.exportAll(model: model)
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
        }

        CommandGroup(after: .textEditing) {
            Button("Find") {
                NotificationCenter.default.post(name: .focusSearch, object: nil)
            }
            .keyboardShortcut("f", modifiers: .command)
        }

        CommandMenu("Go") {
            ForEach(NavigationShortcut.allCases, id: \.self) { shortcut in
                Button(shortcut.title) {
                    model.route = shortcut.route
                }
                .keyboardShortcut(KeyEquivalent(Character("\(shortcut.rawValue)")), modifiers: .command)
            }
        }
    }
}

/// Writes every saved note to a folder the user picks.
@MainActor
enum NoteExportActions {
    static func exportAll(model: AppModel) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Export"
        panel.message = "Choose a folder for the exported notes."
        guard panel.runModal() == .OK, let folder = panel.url else { return }

        // Titles come from watch history, then from saved shelves. Anything else falls back to the ID.
        var sources = NoteExport.sources(from: model.viewing.data.sessions)
        for video in model.library.folders.flatMap(\.videos) where sources[video.id] == nil {
            sources[video.id] = NoteSource(title: video.title, channel: video.channel)
        }

        let notes = model.annotations.data.notes
            .sorted { $0.key < $1.key }
            .map { (videoID: $0.key, note: $0.value) }
        let files = NoteExport.batch(notes: notes, metadata: { sources[$0] }, exportedOn: Date(), calendar: .current)

        do {
            for file in files {
                try file.contents.write(to: folder.appendingPathComponent(file.fileName), atomically: true, encoding: .utf8)
            }
            report(title: "Exported \(files.count) \(files.count == 1 ? "note" : "notes")",
                   message: folder.path)
        } catch {
            report(title: "Some notes could not be exported", message: error.localizedDescription)
        }
    }

    static func report(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
