import XCTest
@testable import YTClient

final class MarkdownParserTests: XCTestCase {
    func testHeadingLevelsNeedASpace() {
        XCTAssertEqual(MarkdownParser.parse("## Key idea"), [.heading(level: 2, text: "Key idea")])
        XCTAssertEqual(MarkdownParser.parse("#hashtag"), [.paragraph("#hashtag")])
    }

    func testParagraphLinesJoinUntilBlankLine() {
        let blocks = MarkdownParser.parse("first line\nsecond line\n\nnew paragraph")
        XCTAssertEqual(blocks, [.paragraph("first line\nsecond line"), .paragraph("new paragraph")])
    }

    func testBulletAndNumberedLists() {
        let blocks = MarkdownParser.parse("- one\n- two\n1. first\n2. second")
        XCTAssertEqual(blocks, [
            .list([MDListItem(depth: 0, marker: .bullet, checked: nil, text: "one"),
                   MDListItem(depth: 0, marker: .bullet, checked: nil, text: "two")]),
            .list([MDListItem(depth: 0, marker: .number(1), checked: nil, text: "first"),
                   MDListItem(depth: 0, marker: .number(2), checked: nil, text: "second")]),
        ])
    }

    func testNestedListDepthFromIndentation() {
        let blocks = MarkdownParser.parse("- parent\n  - child\n    - grandchild")
        guard case .list(let items) = blocks.first else { return XCTFail("expected a list") }
        XCTAssertEqual(items.map(\.depth), [0, 1, 2])
    }

    func testTaskItemsAreChecked() {
        let blocks = MarkdownParser.parse("- [ ] open\n- [x] done\n- [X] also done")
        guard case .list(let items) = blocks.first else { return XCTFail("expected a list") }
        XCTAssertEqual(items.map(\.checked), [false, true, true])
        XCTAssertEqual(items.map(\.text), ["open", "done", "also done"])
    }

    func testBlockquote() {
        XCTAssertEqual(MarkdownParser.parse("> quoted\n> more"), [.quote(["quoted", "more"])])
    }

    func testCalloutWithTitle() {
        let blocks = MarkdownParser.parse("> [!warning] Watch out\n> Captions are auto-generated.")
        XCTAssertEqual(blocks, [.callout(kind: "warning", title: "Watch out", lines: ["Captions are auto-generated."])])
    }

    func testCalloutWithoutTitleUsesKind() {
        XCTAssertEqual(MarkdownParser.parse("> [!tip]\n> Read slowly."),
                       [.callout(kind: "tip", title: "Tip", lines: ["Read slowly."])])
    }

    func testFencedCodeKeepsBlankLinesAndLanguage() {
        let blocks = MarkdownParser.parse("```swift\nlet a = 1\n\nlet b = 2\n```")
        XCTAssertEqual(blocks, [.code(language: "swift", text: "let a = 1\n\nlet b = 2")])
    }

    func testUnclosedFenceRunsToEnd() {
        XCTAssertEqual(MarkdownParser.parse("```\ncode"), [.code(language: nil, text: "code")])
    }

    func testTable() {
        let blocks = MarkdownParser.parse("| German | English |\n| --- | :---: |\n| Haus | house |\n| Hund | dog |")
        XCTAssertEqual(blocks, [.table(header: ["German", "English"], rows: [["Haus", "house"], ["Hund", "dog"]])])
    }

    func testPipeLineWithoutSeparatorIsParagraph() {
        XCTAssertEqual(MarkdownParser.parse("| just | text |"), [.paragraph("| just | text |")])
    }

    func testRules() {
        XCTAssertEqual(MarkdownParser.parse("---"), [.rule])
        XCTAssertEqual(MarkdownParser.parse("* * *"), [.rule])
    }

    func testDashListIsNotARule() {
        guard case .list = MarkdownParser.parse("- item").first else { return XCTFail("expected a list") }
    }
}

final class MarkdownInlineTests: XCTestCase {
    func testWikilinkShowsAliasAndLinks() {
        let s = MarkdownInline.attributed("See [[Stoic ethics|the notes]] today")
        XCTAssertEqual(String(s.characters), "See the notes today")
        let links = s.runs.compactMap { $0.link }
        XCTAssertEqual(links.first?.scheme, "obsidian-link")
    }

    func testWikilinkWithoutAliasShowsTarget() {
        let s = MarkdownInline.attributed("[[Maths]]")
        XCTAssertEqual(String(s.characters), "Maths")
    }

    func testTagsBecomeLinks() {
        let s = MarkdownInline.attributed("Notes on #german and #maths/algebra.")
        XCTAssertEqual(String(s.characters), "Notes on #german and #maths/algebra.")
        XCTAssertEqual(s.runs.compactMap { $0.link?.scheme }.filter { $0 == "obsidian-tag" }.count, 2)
    }

    func testHashInsideCodeIsNotATag() {
        let s = MarkdownInline.attributed("Use `#include` here")
        XCTAssertFalse(s.runs.contains { $0.link != nil })
    }

    func testHighlightGetsBackground() {
        let s = MarkdownInline.attributed("a ==key idea== b")
        XCTAssertEqual(String(s.characters), "a key idea b")
        let highlighted = s.runs
            .filter { s[$0.range][AttributeScopes.AppKitAttributes.BackgroundColorAttribute.self] != nil }
            .map { String(s[$0.range].characters) }
        XCTAssertEqual(highlighted, ["key idea"])
    }

    func testBoldAndItalicSurvive() {
        let s = MarkdownInline.attributed("**bold** and *italic*")
        XCTAssertEqual(String(s.characters), "bold and italic")
        let fonts = s.runs.compactMap { $0.inlinePresentationIntent }
        XCTAssertTrue(fonts.contains { $0.contains(.stronglyEmphasized) })
        XCTAssertTrue(fonts.contains { $0.contains(.emphasized) })
    }
}
