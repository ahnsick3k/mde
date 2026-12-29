import XCTest
@testable import MDE

final class ExternalChangeScenarioTests: XCTestCase {
    func testChangeMatrixAndFreshDiskSaveBoundary() {
        let file = URL(fileURLWithPath: "/tmp/matrix.md")
        let cases: [(String, String, DocumentSession.Change)] = [
            ("base", "base", .unchanged),
            ("base", "external", .externalOnly),
            ("local", "base", .localOnly),
            ("local", "external", .conflict),
            ("same", "same", .unchanged)
        ]
        for (local, disk, expected) in cases {
            let session = DocumentSession(fileURL: file, baseContent: "base", localContent: local, diskContent: disk)
            XCTAssertEqual(session.change, expected, "local: \(local), disk: \(disk)")
            XCTAssertTrue(session.canSave(currentDiskContent: "base"))
            XCTAssertTrue(session.canSave(currentDiskContent: local))
            XCTAssertFalse(session.canSave(currentDiskContent: "another change"))
            XCTAssertFalse(session.canSave(currentDiskContent: nil))
        }
        let stale = DocumentSession(fileURL: file, baseContent: "base", localContent: "local", diskContent: "base")
        XCTAssertFalse(stale.canSave(currentDiskContent: "new external content"))
    }

    func testOwnSaveUsesExactBytesIncludingBOM() {
        let saved = Data([0xef, 0xbb, 0xbf]) + Data("한글".utf8)
        let hash = DocumentSession.hash(saved)
        XCTAssertTrue(FileWatcher.isOwnSave(diskData: saved, savedHash: hash))
        XCTAssertFalse(FileWatcher.isOwnSave(diskData: Data("한글".utf8), savedHash: hash))
        XCTAssertFalse(FileWatcher.isOwnSave(diskData: saved, savedHash: nil))
        XCTAssertFalse(FileWatcher.isOwnSave(diskData: Data(), savedHash: hash))
        XCTAssertTrue(FileWatcher.isOwnSave(diskData: Data(), savedHash: DocumentSession.hash(Data())))
    }

    func testHistoryRetainsNewestTwentyAndSevenDayBoundaryPerDocument() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let history = RecoveryHistory(rootURL: root)
        let file = URL(fileURLWithPath: "/tmp/history-a.md")
        let other = URL(fileURLWithPath: "/tmp/history-b.md")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        for index in 0..<22 {
            try history.save("\(index)", for: file, date: now.addingTimeInterval(Double(index)))
        }
        XCTAssertEqual(try history.list(for: file).map(\.content), (2..<22).reversed().map(String.init))
        try history.save("other", for: other, date: now)
        try history.cleanup(for: file, now: now.addingTimeInterval(7 * 86400 + 2))
        XCTAssertEqual(try history.list(for: file).last?.content, "2")
        try history.cleanup(for: file, now: now.addingTimeInterval(7 * 86400 + 3))
        XCTAssertEqual(try history.list(for: file).last?.content, "3")
        XCTAssertEqual(try history.list(for: other).map(\.content), ["other"])
    }

    func testBaselineCandidatesRemainIndependentForPrioritySelection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ReviewBaseline(rootURL: root)
        let file = URL(fileURLWithPath: "/tmp/baseline.md")
        let other = URL(fileURLWithPath: "/tmp/other-baseline.md")
        for kind in [ReviewBaseline.Kind.lastReviewed, .lastOpened, .gitHead] {
            XCTAssertNil(try store.load(for: file, kind: kind))
        }
        try store.update("opened", for: file, kind: .lastOpened)
        try store.update("head", for: file, kind: .gitHead)
        try store.update("reviewed", for: file, kind: .lastReviewed)
        try store.update("new head", for: file, kind: .gitHead)
        XCTAssertEqual(try store.load(for: file, kind: .lastReviewed)?.content, "reviewed")
        XCTAssertEqual(try store.load(for: file, kind: .lastOpened)?.content, "opened")
        XCTAssertEqual(try store.load(for: file, kind: .gitHead)?.content, "new head")
        XCTAssertNil(try store.load(for: other, kind: .lastReviewed))
    }
}
