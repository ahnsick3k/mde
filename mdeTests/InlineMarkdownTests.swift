import XCTest
@testable import MDE

final class InlineMarkdownTests: XCTestCase {
    func testBrTagIsRendered() {
        XCTAssertEqual(InlineMarkdown.render("a<br>b"), "a<br>b")
    }

    func testBrSelfClosingTagIsRendered() {
        XCTAssertEqual(InlineMarkdown.render("a<br />b"), "a<br>b")
    }

    func testBrTagIsCaseInsensitive() {
        XCTAssertEqual(InlineMarkdown.render("a<BR>b"), "a<br>b")
    }

    func testBold() {
        XCTAssertEqual(InlineMarkdown.render("**hi**"), "<strong>hi</strong>")
    }

    func testItalic() {
        XCTAssertEqual(InlineMarkdown.render("*hi*"), "<em>hi</em>")
    }

    func testInlineCodeIsNotDoubleEscaped() {
        XCTAssertEqual(InlineMarkdown.render("`x`"), "<code>x</code>")
    }

    func testLink() {
        XCTAssertEqual(
            InlineMarkdown.render("[t](http://e.com)"),
            "<a href=\"http://e.com\">t</a>"
        )
    }

    func testImage() {
        XCTAssertEqual(
            InlineMarkdown.render("![alt](a.png)"),
            "<img src=\"a.png\" alt=\"alt\">"
        )
    }

    func testStrikethrough() {
        XCTAssertEqual(InlineMarkdown.render("~~x~~"), "<del>x</del>")
    }

    func testHtmlIsEscaped() {
        XCTAssertEqual(InlineMarkdown.render("a & b"), "a &amp; b")
    }

    func testEscapeHTMLAllEntities() {
        XCTAssertEqual(
            InlineMarkdown.escapeHTML("<a> & \"b\""),
            "&lt;a&gt; &amp; &quot;b&quot;"
        )
    }
}
