import XCTest
@testable import MDE

final class DocumentSessionTests: XCTestCase {
    func testChangeAndSaveSafety() {
        var session = DocumentSession(fileURL: URL(fileURLWithPath: "/tmp/a"), baseContent: "base")
        XCTAssertEqual(session.change, .unchanged)
        session.localContent = "local"
        XCTAssertEqual(session.change, .localOnly)
        XCTAssertTrue(session.canSave(currentDiskContent: "base"))
        session.diskContent = "external"
        XCTAssertEqual(session.change, .conflict)
        XCTAssertFalse(session.canSave(currentDiskContent: "external"))
        XCTAssertFalse(session.canSave(currentDiskContent: nil))
        session.localContent = "base"
        XCTAssertEqual(session.change, .externalOnly)
        session.localContent = "external"
        XCTAssertEqual(session.change, .unchanged)
        XCTAssertTrue(session.canSave(currentDiskContent: "external"))
    }

    func testSHA256() {
        XCTAssertEqual(DocumentSession.hash("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
