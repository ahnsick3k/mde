import XCTest
@testable import MDE

final class ParagraphDiffTests: XCTestCase {
    func testModifiedTokensAndClassification() {
        let changes = ParagraphDiff.compare(old: "# Title\n\n- [ ] 15% [link](https://a)", new: "# Title\n\n- [x] 25% [link](https://b)")
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(changes[0].kind, .modified)
        XCTAssertEqual(changes[0].new?.section, "# Title")
        XCTAssertEqual(changes[0].filters, [.number, .link, .checkbox])
        XCTAssertFalse(changes[0].oldHighlights.isEmpty)
        XCTAssertFalse(changes[0].newHighlights.isEmpty)
    }

    func testDeletionAndInsertion() {
        let changes = ParagraphDiff.compare(old: "one\n\ntwo", new: "one")
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(changes[0].kind, .deleted)
        XCTAssertTrue(changes[0].filters.contains(.deletion))
        XCTAssertEqual(ParagraphDiff.compare(old: "", new: "new").first?.kind, .added)
    }
}
