import Foundation

/// Reads and writes one Codable value as JSON. Dates are ISO 8601 so files stay readable.
struct JSONStore<Value: Codable> {
    let url: URL

    /// Returns nil when no file exists yet, so callers can seed defaults.
    func load() throws -> Value? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try Self.decoder.decode(Value.self, from: data)
    }

    func save(_ value: Value) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder.encode(value).write(to: url, options: .atomic)
    }

    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

enum AppPaths {
    /// `YTCLIENT_DATA_DIR` overrides the folder, so tests and screenshots never touch real data.
    static var supportDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["YTCLIENT_DATA_DIR"] {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("YTClient", isDirectory: true)
    }
}
