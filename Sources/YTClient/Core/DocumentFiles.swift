import Foundation

/// Where imported document files (PDFs, EPUBs) are kept.
enum DocumentFiles {
    static var directory: URL {
        AppPaths.supportDirectory.appendingPathComponent("Documents", isDirectory: true)
    }

    static func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }
}
