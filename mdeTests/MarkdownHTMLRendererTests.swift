import XCTest
@testable import MDE

final class MarkdownHTMLRendererTests: XCTestCase {
    func testBlockAndInlineFixtures() {
        let fixtures: [(String, String)] = [
            ("# Title\n## Second\n### Third\n#### Fourth", "<h1>Title</h1>\n<h2>Second</h2>\n<h3>Third</h3>\n<h4>Fourth</h4>\n"),
            ("##### Fifth\r\n###### Sixth", "<h5>Fifth</h5>\n<h6>Sixth</h6>\n"),
            ("- one\n* two\n\n1. first\n2. second", "<ul>\n<li>one</li>\n<li>two</li>\n</ul>\n<ol>\n<li>first</li>\n<li>second</li>\n</ol>\n"),
            ("```swift\nlet x = 1 < 2\n```", "<pre><code>let x = 1 &lt; 2</code></pre>\n"),
            ("| Name | Value |\n| --- | --- |\n| A | B |", "<table>\n<thead><tr>\n<th>Name</th>\n<th>Value</th>\n</tr></thead>\n<tbody>\n<tr>\n<td>A</td>\n<td>B</td>\n</tr>\n</tbody></table>\n"),
            ("[link](https://example.com) ![alt](image.png)", "<p><a href=\"https://example.com\">link</a> <img src=\"image.png\" alt=\"alt\"></p>\n"),
            ("- [ ] todo\n- [x] done", "<ul>\n<li class=\"task-list-item\"><input type=\"checkbox\" disabled >todo</li>\n<li class=\"task-list-item\"><input type=\"checkbox\" disabled checked>done</li>\n</ul>\n"),
            ("> quote\n\n---", "<blockquote><p>quote</p></blockquote>\n<hr>\n"),
            ("**bold** *italic* ~~deleted~~ `code`", "<p><strong>bold</strong> <em>italic</em> <del>deleted</del> <code>code</code></p>\n"),
            ("<tag> & \"quoted\"\n\n```\n<a>&\"\n```", "<p>&lt;tag&gt; &amp; &quot;quoted&quot;</p>\n<pre><code>&lt;a&gt;&amp;&quot;</code></pre>\n")
        ]
        for (markdown, expected) in fixtures {
            XCTAssertEqual(MarkdownHTMLRenderer.render(markdown), expected, "Fixture: \(markdown)")
        }
    }

    @MainActor
    func testPreviewAndExportUseTheSameBody() {
        let markdown = "# Title\n\n- [x] done\n\n![alt](image.png)\n\n```\n<code>\n```"
        let expected = MarkdownHTMLRenderer.render(markdown)
        XCTAssertEqual(MarkdownRenderedPreview.renderBody(markdown), expected)
        XCTAssertEqual(ExportService.renderBody(markdown), expected)
    }
}
