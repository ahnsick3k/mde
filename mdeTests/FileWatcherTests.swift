import XCTest
@testable import MDE

final class FileWatcherTests: XCTestCase {
    func testOwnSaveRequiresMatchingHash() {
        let data = Data("saved".utf8)
        XCTAssertTrue(FileWatcher.isOwnSave(diskData: data, savedHash: DocumentSession.hash(data)))
        XCTAssertFalse(FileWatcher.isOwnSave(diskData: Data("changed".utf8), savedHash: DocumentSession.hash(data)))
        XCTAssertFalse(FileWatcher.isOwnSave(diskData: data, savedHash: nil))
    }

    func testAtomicReplacementAndSubsequentWrite() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("note.md")
        try Data("initial".utf8).write(to: file)
        let replaced = expectation(description: "replacement")
        let written = expectation(description: "subsequent write")
        var count = 0
        let watcher = FileWatcher(url: file, debounce: 0.05, queue: .main) {
            count += 1
            if count == 1 { replaced.fulfill() }
            if count == 2 { written.fulfill() }
        }
        watcher.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            try? Data("replacement".utf8).write(to: file, options: .atomic)
        }
        wait(for: [replaced], timeout: 3)
        try Data("second".utf8).write(to: file)
        wait(for: [written], timeout: 3)
        watcher.stop()
    }
}
