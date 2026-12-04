import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Imports PDFs onto a shelf: pick a file, read and OCR it in the background, then add it.
enum PDFImport {
    @MainActor
    static func run(model: AppModel, folderID: Folder.ID) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a PDF to add to this shelf."
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let name = url.lastPathComponent
        let status = ImportStatusPanel(fileName: name)
        status.show()
        Task<Void, Never> { @MainActor in
            do {
                _ = try await PDFImporter.importPDF(
                    at: url,
                    folderID: folderID,
                    library: model.library,
                    texts: model.documentTexts
                )
                status.hide()
            } catch {
                status.hide()
                showError(error, fileName: name)
            }
        }
    }

    @MainActor
    private static func showError(_ error: Error, fileName: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        if let importError = error as? PDFImportError, importError == .locked {
            alert.messageText = "\"\(fileName)\" is locked"
        } else {
            alert.messageText = "Couldn't import \"\(fileName)\""
        }
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}

/// A small sheet with a spinner, shown while a PDF is read and OCR'd.
@MainActor
private final class ImportStatusPanel {
    private let panel: NSPanel

    init(fileName: String) {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 110),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        panel.title = "Importing PDF"
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: ImportStatusView(fileName: fileName))
    }

    func show() {
        if let host = NSApp.keyWindow {
            host.beginSheet(panel)
        } else {
            panel.center()
            panel.makeKeyAndOrderFront(nil)
        }
    }

    func hide() {
        if let host = panel.sheetParent {
            host.endSheet(panel)
        } else {
            panel.orderOut(nil)
        }
    }
}

private struct ImportStatusView: View {
    let fileName: String

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Reading \(fileName)…")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(width: 340)
    }
}
