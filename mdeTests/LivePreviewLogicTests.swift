import XCTest
@testable import MDE

final class LivePreviewLogicTests: XCTestCase {

    // MARK: - 리스트 Enter 연속

    func testBulletContinuation() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "- hello", caretOffset: 7),
            .insert("\n- ")
        )
    }

    func testBulletContinuationKeepsIndentAndMarker() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "  * hello", caretOffset: 9),
            .insert("\n  * ")
        )
    }

    func testBulletContinuationInMiddleSplitsContent() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "- hello", caretOffset: 4),
            .insert("\n- ")
        )
    }

    func testEmptyBulletExitsList() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "- ", caretOffset: 2),
            .exitList(prefixLength: 2)
        )
    }

    func testTaskContinuationResetsCheckbox() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "- [x] done", caretOffset: 10),
            .insert("\n- [ ] ")
        )
    }

    func testEmptyTaskExitsList() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "- [ ] ", caretOffset: 6),
            .exitList(prefixLength: 6)
        )
    }

    func testNumberedContinuationIncrements() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "3. third", caretOffset: 8),
            .insert("\n4. ")
        )
    }

    func testNumberedContinuationKeepsParenDelimiter() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "9) ninth", caretOffset: 8),
            .insert("\n10) ")
        )
    }

    func testQuoteContinuation() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "> quoted", caretOffset: 8),
            .insert("\n> ")
        )
    }

    func testNestedQuoteContinuation() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "> > deep", caretOffset: 8),
            .insert("\n> > ")
        )
    }

    func testEmptyQuoteExits() {
        XCTAssertEqual(
            LivePreviewLogic.continuation(forLine: "> ", caretOffset: 2),
            .exitList(prefixLength: 2)
        )
    }

    func testPlainLineHasNoContinuation() {
        XCTAssertNil(LivePreviewLogic.continuation(forLine: "hello", caretOffset: 5))
        XCTAssertNil(LivePreviewLogic.continuation(forLine: "# heading", caretOffset: 9))
    }

    func testCaretInsidePrefixHasNoContinuation() {
        XCTAssertNil(LivePreviewLogic.continuation(forLine: "- hello", caretOffset: 1))
    }

    // MARK: - 체크박스 토글

    func testCheckboxToggleChecks() {
        let toggle = LivePreviewLogic.checkboxToggle(inLine: "- [ ] todo")
        XCTAssertEqual(toggle?.range, NSRange(location: 3, length: 1))
        XCTAssertEqual(toggle?.replacement, "x")
        XCTAssertEqual(toggle?.contentOffset, 6)
    }

    func testCheckboxToggleUnchecks() {
        let toggle = LivePreviewLogic.checkboxToggle(inLine: "  - [x] done")
        XCTAssertEqual(toggle?.range, NSRange(location: 5, length: 1))
        XCTAssertEqual(toggle?.replacement, " ")
        XCTAssertEqual(toggle?.contentOffset, 8)
    }

    func testNonCheckboxLineHasNoToggle() {
        XCTAssertNil(LivePreviewLogic.checkboxToggle(inLine: "- todo"))
        XCTAssertNil(LivePreviewLogic.checkboxToggle(inLine: "plain"))
    }

    // MARK: - 표 Tab 이동

    private let table = "| Name | Age |\n| --- | --- |\n| Ahn | 30 |\n| Kim | 25 |"

    func testTabMovesToNextCellSelectingContent() {
        // 커서: 헤더 첫 셀 "Name" 안
        let caret = (table as NSString).range(of: "Name").location
        let navigation = LivePreviewLogic.tableNavigation(in: table, caret: caret, forward: true)
        let ageRange = (table as NSString).range(of: "Age")
        XCTAssertEqual(navigation, .select(ageRange))
    }

    func testTabSkipsSeparatorRow() {
        // 헤더 마지막 셀에서 Tab → 구분행 건너뛰고 본문 첫 셀
        let caret = (table as NSString).range(of: "Age").location
        let navigation = LivePreviewLogic.tableNavigation(in: table, caret: caret, forward: true)
        let ahnRange = (table as NSString).range(of: "Ahn")
        XCTAssertEqual(navigation, .select(ahnRange))
    }

    func testShiftTabMovesToPreviousCell() {
        let caret = (table as NSString).range(of: "Ahn").location
        let navigation = LivePreviewLogic.tableNavigation(in: table, caret: caret, forward: false)
        let ageRange = (table as NSString).range(of: "Age")
        XCTAssertEqual(navigation, .select(ageRange))
    }

    func testShiftTabAtFirstCellReturnsNil() {
        let caret = (table as NSString).range(of: "Name").location
        XCTAssertNil(LivePreviewLogic.tableNavigation(in: table, caret: caret, forward: false))
    }

    func testTabAtLastCellAppendsRow() {
        let caret = (table as NSString).range(of: "25").location
        let navigation = LivePreviewLogic.tableNavigation(in: table, caret: caret, forward: true)
        XCTAssertEqual(
            navigation,
            .appendRow(
                insertAt: (table as NSString).length,
                rowText: "\n|  |  |",
                selectionInRow: NSRange(location: 3, length: 0)
            )
        )
    }

    func testTabInEmptyCellSelectsNextCell() {
        let text = "|  | b |"
        // 첫 셀 내부 공백 사이
        let navigation = LivePreviewLogic.tableNavigation(in: text, caret: 2, forward: true)
        XCTAssertEqual(navigation, .select(NSRange(location: 5, length: 1)))
    }

    func testTabOutsideTableReturnsNil() {
        let text = "hello\nworld"
        XCTAssertNil(LivePreviewLogic.tableNavigation(in: text, caret: 2, forward: true))
    }

    func testTabInSeparatorMovesToBody() {
        let caret = (table as NSString).range(of: "---").location
        let navigation = LivePreviewLogic.tableNavigation(in: table, caret: caret, forward: true)
        let ahnRange = (table as NSString).range(of: "Ahn")
        XCTAssertEqual(navigation, .select(ahnRange))
    }

    // MARK: - 단독 이미지 줄

    func testStandaloneImage() {
        let image = LivePreviewLogic.standaloneImage(inLine: "![cat](images/cat.png)")
        XCTAssertEqual(image, LivePreviewLogic.StandaloneImage(alt: "cat", path: "images/cat.png"))
    }

    func testStandaloneImageWithTitleAndAnglePath() {
        let image = LivePreviewLogic.standaloneImage(inLine: "  ![my pic](<my pic.png> \"title\")  ")
        XCTAssertEqual(image, LivePreviewLogic.StandaloneImage(alt: "my pic", path: "my pic.png"))
    }

    func testInlineImageIsNotStandalone() {
        XCTAssertNil(LivePreviewLogic.standaloneImage(inLine: "before ![cat](cat.png)"))
        XCTAssertNil(LivePreviewLogic.standaloneImage(inLine: "![cat](cat.png) after"))
        XCTAssertNil(LivePreviewLogic.standaloneImage(inLine: "[link](cat.png)"))
    }

    func testLocalImageURLRelative() {
        let base = URL(fileURLWithPath: "/Users/test/notes")
        XCTAssertEqual(
            LivePreviewLogic.localImageURL(path: "images/cat.png", baseURL: base)?.path,
            "/Users/test/notes/images/cat.png"
        )
    }

    func testLocalImageURLAbsoluteAndFileScheme() {
        XCTAssertEqual(
            LivePreviewLogic.localImageURL(path: "/tmp/cat.png", baseURL: nil)?.path,
            "/tmp/cat.png"
        )
        XCTAssertEqual(
            LivePreviewLogic.localImageURL(path: "file:///tmp/cat.png", baseURL: nil)?.path,
            "/tmp/cat.png"
        )
    }

    func testRemoteImageURLReturnsNil() {
        let base = URL(fileURLWithPath: "/Users/test/notes")
        XCTAssertNil(LivePreviewLogic.localImageURL(path: "https://example.com/cat.png", baseURL: base))
        XCTAssertNil(LivePreviewLogic.localImageURL(path: "data:image/png;base64,AAAA", baseURL: base))
        XCTAssertNil(LivePreviewLogic.localImageURL(path: "cat.png", baseURL: nil))
    }

    func testImageDisplaySizeCapsHeight() {
        // 800x800, 폭 600 / 높이 320 캡 → 320x320
        XCTAssertEqual(
            LivePreviewLogic.imageDisplaySize(
                imageSize: CGSize(width: 800, height: 800),
                maxWidth: 600,
                maxHeight: 320
            ),
            CGSize(width: 320, height: 320)
        )
    }

    func testImageDisplaySizeCapsWidthKeepingAspect() {
        XCTAssertEqual(
            LivePreviewLogic.imageDisplaySize(
                imageSize: CGSize(width: 1200, height: 600),
                maxWidth: 600,
                maxHeight: 320
            ),
            CGSize(width: 600, height: 300)
        )
    }

    func testImageDisplaySizeDoesNotUpscale() {
        XCTAssertEqual(
            LivePreviewLogic.imageDisplaySize(
                imageSize: CGSize(width: 100, height: 50),
                maxWidth: 600,
                maxHeight: 320
            ),
            CGSize(width: 100, height: 50)
        )
    }
}
