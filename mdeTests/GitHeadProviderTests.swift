import XCTest
@testable import MDE

final class GitHeadProviderTests: XCTestCase {
    private func git(_ args: [String], at directory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = args
        process.currentDirectoryURL = directory
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }

    func testHeadAndMissingCases() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("note.md")
        let provider = GitHeadProvider()
        XCTAssertNil(provider.content(for: file))
        try git(["init"], at: dir)
        try Data("original".utf8).write(to: file)
        XCTAssertNil(provider.content(for: file))
        try git(["add", "note.md"], at: dir)
        XCTAssertNil(provider.content(for: file))
        try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-m", "test"], at: dir)
        try Data("changed".utf8).write(to: file)
        XCTAssertEqual(provider.content(for: file), Data("original".utf8))
        XCTAssertNil(provider.content(for: dir.appendingPathComponent("untracked.md")))
        XCTAssertNil(GitHeadProvider(gitURL: dir.appendingPathComponent("missing")).content(for: file))
    }
}
