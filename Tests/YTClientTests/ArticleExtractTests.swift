import XCTest
@testable import YTClient

final class ArticleExtractTests: XCTestCase {
    private let longParagraph = "The river had risen overnight, and by morning the lower streets were under a foot of brown water that nobody had expected."
    private let secondParagraph = "Residents gathered on the bridge to watch the council vote on the new levee, which would take three years to finish."

    func testPrefersOgTitleOverTitleTag() {
        let html = """
        <html><head><title>Site Name | Story</title>
        <meta property="og:title" content="The Flood Story">
        </head><body><article><p>\(longParagraph)</p></article></body></html>
        """
        XCTAssertEqual(ArticleExtract.extract(html: html).title, "The Flood Story")
    }

    func testFallsBackToTitleTag() {
        let html = "<html><head><title>  A   Plain   Title </title></head><body><article><p>\(longParagraph)</p></article></body></html>"
        XCTAssertEqual(ArticleExtract.extract(html: html).title, "A Plain Title")
    }

    func testDropsNavAndFooterText() {
        let html = """
        <html><head><title>Story</title></head><body>
        <nav><p>Home navigation link text that is long enough to be a paragraph here</p></nav>
        <header><p>Site header boilerplate that should never appear in the reader at all</p></header>
        <article>
          <h1>The Flood</h1>
          <p>\(longParagraph)</p>
          <p>\(secondParagraph)</p>
        </article>
        <footer><p>Copyright footer text that should be dropped from the extracted article</p></footer>
        <aside><p>Related sidebar teaser that is long enough but is not the article body</p></aside>
        <script>var x = "Script text that is definitely not article content at all here";</script>
        </body></html>
        """
        let article = ArticleExtract.extract(html: html)
        let joined = article.segments.joined(separator: "\n")
        XCTAssertFalse(joined.contains("navigation link"))
        XCTAssertFalse(joined.contains("header boilerplate"))
        XCTAssertFalse(joined.contains("Copyright footer"))
        XCTAssertFalse(joined.contains("sidebar teaser"))
        XCTAssertFalse(joined.contains("Script text"))
        XCTAssertEqual(article.segments, ["# The Flood", longParagraph, secondParagraph])
    }

    func testHeadingsKeepPrefixAndOrder() {
        let html = """
        <article>
          <h2>Background</h2>
          <p>\(longParagraph)</p>
          <h3>What happened next</h3>
          <p>\(secondParagraph)</p>
        </article>
        """
        XCTAssertEqual(ArticleExtract.extract(html: html).segments, [
            "## Background", longParagraph, "### What happened next", secondParagraph,
        ])
    }

    func testFindsMainContentWithoutArticleElement() {
        let html = """
        <html><body>
        <div class="menu"><p>Short menu item</p><p>Another menu item</p></div>
        <div class="sidebar"><p>Trending now on this site, look at these popular stories today</p></div>
        <div class="content">
          <p>\(longParagraph)</p>
          <p>\(secondParagraph)</p>
          <p>Short caption.</p>
        </div>
        </body></html>
        """
        XCTAssertEqual(ArticleExtract.extract(html: html).segments, [longParagraph, secondParagraph])
    }

    func testPrefersMainOverDivWhenNoArticle() {
        let html = """
        <html><body>
        <div><p>\(secondParagraph)</p></div>
        <main><p>\(longParagraph)</p></main>
        </body></html>
        """
        XCTAssertEqual(ArticleExtract.extract(html: html).segments, [longParagraph])
    }

    func testDropsShortParagraphsAndCollapsesWhitespace() {
        let html = """
        <article>
          <p>  Too short.  </p>
          <p>The   river\n\thad risen overnight,   and by morning the lower streets were under a foot of brown water that nobody had expected.</p>
        </article>
        """
        XCTAssertEqual(ArticleExtract.extract(html: html).segments, [
            "The river had risen overnight, and by morning the lower streets were under a foot of brown water that nobody had expected.",
        ])
    }

    func testEmptyOrImageOnlyInputYieldsNoSegments() {
        XCTAssertEqual(ArticleExtract.extract(html: "").segments, [])
        XCTAssertEqual(ArticleExtract.extract(html: "<html><body><img src='a.png'></body></html>").segments, [])
    }
}
