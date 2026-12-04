import SwiftUI
import AppKit

@main
struct YTClientApp: App {
    @State private var model = AppModel()

    init() {
        // Needed when launched via `swift run`, so the window comes to the front.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("Shelves", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 1000, minHeight: 660)
        }
        .defaultSize(width: 1180, height: 780)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands { ShelvesCommands(model: model) }

        WindowGroup("Reader", for: ReaderRef.self) { $ref in
            if let ref {
                ReaderWindow(ref: ref).environment(model)
            }
        }
        .defaultSize(width: 760, height: 820)

        WindowGroup("Player", for: PlaySession.self) { $session in
            if let session {
                PlayerWindow(session: session).environment(model)
            }
        }
        .defaultSize(width: 960, height: 540)

        Settings {
            SettingsView().environment(model)
        }
    }
}
