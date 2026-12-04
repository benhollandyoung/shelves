import XCTest
@testable import YTClient

final class PlayerFeatureChapterTests: XCTestCase {
    /// A French transcript as pasted from YouTube: chapter headings are untimed text lines.
    private let realistic = """
    Chapter 1: Début
    0:00
    bonjour à tous et bienvenue dans cette vidéo
    0:06
    aujourd'hui on va parler de jardinage
    [Musique]
    Chapter 2: Le sol
    1:12
    il faut d'abord regarder la terre
    1:20
    et voir si elle est argileuse
    Chapter 3: Les semis
    4:05
    on passe maintenant aux semis
    """

    func testRealisticFrenchTranscriptGivesChapterStarts() {
        let lines = TranscriptParser.parse(realistic)
        let chapters = transcriptChapters(in: lines)
        XCTAssertEqual(chapters, [
            Chapter(title: "Chapter 1: Début", start: 0),
            Chapter(title: "Chapter 2: Le sol", start: 72),
            Chapter(title: "Chapter 3: Les semis", start: 245),
        ])
    }

    func testStartIsFirstTimedLineAfterHeadingNotTheHeadingItself() {
        let lines = [
            TranscriptLine(start: nil, text: "Chapter 1: Intro"),
            TranscriptLine(start: nil, text: "untimed filler"),
            TranscriptLine(start: 42, text: "first timed words"),
            TranscriptLine(start: 50, text: "later words"),
        ]
        XCTAssertEqual(transcriptChapters(in: lines), [Chapter(title: "Chapter 1: Intro", start: 42)])
    }

    func testTranscriptWithoutHeadingsHasNoChapters() {
        let lines = TranscriptParser.parse("0:00\nhello\n0:05\nworld")
        XCTAssertTrue(transcriptChapters(in: lines).isEmpty)
    }

    func testEmptyTranscriptHasNoChapters() {
        XCTAssertTrue(transcriptChapters(in: []).isEmpty)
    }

    func testHeadingWithNoTimedLineAfterItIsDropped() {
        let lines = TranscriptParser.parse("0:00\nintro\nChapter 2: Fin")
        XCTAssertTrue(transcriptChapters(in: lines).isEmpty)
    }

    func testHeadingWithoutTimedLineBeforeNextHeadingIsDropped() {
        let lines = [
            TranscriptLine(start: nil, text: "Chapter 1: Vide"),
            TranscriptLine(start: nil, text: "Chapter 2: Plein"),
            TranscriptLine(start: 30, text: "du texte"),
        ]
        XCTAssertEqual(transcriptChapters(in: lines), [Chapter(title: "Chapter 2: Plein", start: 30)])
    }

    func testHeadingMatchingIsCaseInsensitiveAndAcceptsDashes() {
        let lines = [
            TranscriptLine(start: nil, text: "CHAPTER 1 - Introduction"),
            TranscriptLine(start: 3, text: "hello"),
            TranscriptLine(start: nil, text: "chapitre 2 – Suite"),
            TranscriptLine(start: 90, text: "suite"),
        ]
        XCTAssertEqual(transcriptChapters(in: lines), [
            Chapter(title: "CHAPTER 1 - Introduction", start: 3),
            Chapter(title: "chapitre 2 – Suite", start: 90),
        ])
    }

    func testOrdinaryLinesMentioningChaptersAreNotHeadings() {
        let lines = [
            TranscriptLine(start: nil, text: "dans le chapter précédent on a vu"),
            TranscriptLine(start: 5, text: "hello"),
        ]
        XCTAssertTrue(transcriptChapters(in: lines).isEmpty)
    }
}
