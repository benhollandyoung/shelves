import XCTest
@testable import YTClient

final class NoteExportTests: XCTestCase {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    /// 2026-12-04 at noon UTC.
    private var exportDate: Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 12))!
    }

    // MARK: YAML quoting

    func testYAMLStringQuotesColonsAndEscapesQuotesAndBackslashes() {
        XCTAssertEqual(NoteExport.yamlString(#"Swift: "Concurrency" \ intro"#),
                       #""Swift: \"Concurrency\" \\ intro""#)
    }

    func testYAMLStringEscapesNewlinesAndTabs() {
        XCTAssertEqual(NoteExport.yamlString("line one\nline\ttwo"), #""line one\nline\ttwo""#)
    }

    func testYAMLStringEscapesOtherControlCharacters() {
        XCTAssertEqual(NoteExport.yamlString("a\u{01}b"), #""a\u0001b""#)
    }

    // MARK: Document

    func testMarkdownHasFrontMatterThenNoteBody() {
        let md = NoteExport.markdown(
            videoID: "abc123",
            source: NoteSource(title: "Fourier: a gentle intro", channel: "Maths \"Nerd\""),
            note: "## Key idea\n\nSignals are sums of sines.\n",
            exportedOn: exportDate,
            calendar: utc
        )
        XCTAssertEqual(md, """
        ---
        title: "Fourier: a gentle intro"
        channel: "Maths \\"Nerd\\""
        url: "https://www.youtube.com/watch?v=abc123"
        exported: 2026-12-04
        ---

        ## Key idea

        Signals are sums of sines.

        """)
    }

    func testMarkdownAddsTrailingNewlineWhenNoteHasNone() {
        let md = NoteExport.markdown(videoID: "x", source: NoteSource(title: "T", channel: "C"),
                                     note: "just text", exportedOn: exportDate, calendar: utc)
        XCTAssertTrue(md.hasSuffix("just text\n"))
    }

    func testMarkdownDoesNotIncludeTranscriptText() {
        let md = NoteExport.markdown(videoID: "x", source: NoteSource(title: "T", channel: "C"),
                                     note: "my note", exportedOn: exportDate, calendar: utc)
        XCTAssertEqual(md.components(separatedBy: "\n").last, "")
        XCTAssertTrue(md.hasSuffix("my note\n"))
    }

    // MARK: File names

    func testSafeFileNameReplacesIllegalCharacters() {
        XCTAssertEqual(NoteExport.safeFileName(#"a/b:c*d?e"f<g>h|i\j"#), "a b c d e f g h i j")
    }

    func testSafeFileNameCollapsesWhitespace() {
        XCTAssertEqual(NoteExport.safeFileName("  Hello \t   world\n again "), "Hello world again")
    }

    func testSafeFileNameCapsLength() {
        let long = String(repeating: "word ", count: 100)
        let name = NoteExport.safeFileName(long)
        XCTAssertLessThanOrEqual(name.count, 120)
        XCTAssertFalse(name.hasSuffix(" "))
    }

    func testSafeFileNameIsNeverEmpty() {
        XCTAssertEqual(NoteExport.safeFileName(""), "Untitled")
        XCTAssertEqual(NoteExport.safeFileName("  ///  "), "Untitled")
        XCTAssertEqual(NoteExport.safeFileName("", fallback: "dQw4w9WgXcQ"), "dQw4w9WgXcQ")
        XCTAssertEqual(NoteExport.safeFileName("...", fallback: "vid"), "vid")
    }

    func testSafeFileNameDoesNotStartWithDot() {
        XCTAssertEqual(NoteExport.safeFileName(".hidden"), "hidden")
    }

    // MARK: Batch

    func testBatchNamesFilesAndSkipsBlankNotes() {
        let titles = ["a": NoteSource(title: "Alpha", channel: "X"), "c": NoteSource(title: "Gamma", channel: "Y")]
        let files = NoteExport.batch(
            notes: [(videoID: "a", note: "one"), (videoID: "b", note: "  \n "), (videoID: "c", note: "three")],
            metadata: { titles[$0] },
            exportedOn: exportDate,
            calendar: utc
        )
        XCTAssertEqual(files.map(\.fileName), ["Alpha.md", "Gamma.md"])
        XCTAssertTrue(files[0].contents.contains(#"url: "https://www.youtube.com/watch?v=a""#))
    }

    func testBatchAppendsIDWhenTitlesCollide() {
        let titles = [
            "one": NoteSource(title: "Same", channel: ""),
            "two": NoteSource(title: "same", channel: ""),
            "three": NoteSource(title: "Other", channel: ""),
        ]
        let files = NoteExport.batch(
            notes: [(videoID: "one", note: "a"), (videoID: "two", note: "b"), (videoID: "three", note: "c")],
            metadata: { titles[$0] },
            exportedOn: exportDate,
            calendar: utc
        )
        XCTAssertEqual(files.map(\.fileName), ["Same one.md", "same two.md", "Other.md"])
    }

    func testBatchFallsBackToVideoIDWithoutMetadata() {
        let files = NoteExport.batch(
            notes: [(videoID: "xyz", note: "note")],
            metadata: { _ in nil },
            exportedOn: exportDate,
            calendar: utc
        )
        XCTAssertEqual(files.map(\.fileName), ["xyz.md"])
        XCTAssertTrue(files[0].contents.contains(#"title: "xyz""#))
    }

    func testBatchNeverProducesDuplicateNames() {
        // Three videos that all share one title: every name must still be unique.
        let files = NoteExport.batch(
            notes: [(videoID: "A", note: "1"), (videoID: "B", note: "2"), (videoID: "C", note: "3")],
            metadata: { _ in NoteSource(title: "A", channel: "") },
            exportedOn: exportDate,
            calendar: utc
        )
        let names = files.map { $0.fileName.lowercased() }
        XCTAssertEqual(names.count, 3)
        XCTAssertEqual(Set(names).count, names.count)
    }

    // MARK: Sources from watch history

    func testSourcesUseTheLatestSessionWithATitle() {
        let older = WatchSession(videoID: "v", title: "Old title", channel: "Old chan",
                                 startedAt: Date(timeIntervalSince1970: 100), seconds: 10)
        let newer = WatchSession(videoID: "v", title: "New title", channel: "New chan",
                                 startedAt: Date(timeIntervalSince1970: 200), seconds: 10)
        let untitled = WatchSession(videoID: "w", title: "", channel: "",
                                    startedAt: Date(timeIntervalSince1970: 300), seconds: 10)
        let sources = NoteExport.sources(from: [newer, older, untitled])
        XCTAssertEqual(sources["v"], NoteSource(title: "New title", channel: "New chan"))
        XCTAssertNil(sources["w"])
    }
}
