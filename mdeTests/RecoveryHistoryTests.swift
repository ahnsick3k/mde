import XCTest
@testable import MDE

final class RecoveryHistoryTests: XCTestCase {
    func testRetentionAndRestore() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let history = RecoveryHistory(rootURL: root)
        let file = URL(fileURLWithPath: "/tmp/note.md")
        let now = Date()
        for index in 0..<22 { try history.save("\(index)", for: file, date: now.addingTimeInterval(Double(index))) }
        let entries = try history.list(for: file)
        XCTAssertEqual(entries.count, 20)
        XCTAssertEqual(try history.restore(entries[0].id, for: file), "21")
        try history.cleanup(for: file, now: now.addingTimeInterval(8 * 86400))
        XCTAssertTrue(try history.list(for: file).isEmpty)
    }

    func testDisabledDoesNotCreateStorage() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let history = RecoveryHistory(rootURL: root, isEnabled: false)
        XCTAssertNil(try history.save("content", for: URL(fileURLWithPath: "/tmp/a")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }
}
