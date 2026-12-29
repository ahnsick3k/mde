import XCTest
@testable import MDE

final class ReviewBaselineTests: XCTestCase {
    func testKindsAndDocumentsAreIndependent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ReviewBaseline(rootURL: root)
        let file = URL(fileURLWithPath: "/tmp/a.md")
        XCTAssertNil(try store.load(for: file, kind: .lastReviewed))
        try store.update("opened", for: file, kind: .lastOpened)
        try store.update("reviewed", for: file, kind: .lastReviewed)
        XCTAssertEqual(try store.load(for: file, kind: .lastOpened)?.content, "opened")
        XCTAssertEqual(try store.load(for: file, kind: .lastReviewed)?.content, "reviewed")
        XCTAssertNil(try store.load(for: URL(fileURLWithPath: "/tmp/b.md"), kind: .lastReviewed))
    }
}
