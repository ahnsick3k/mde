import XCTest
@testable import MDE

final class FileItemTests: XCTestCase {
    private func file(_ path: String) -> FileItem {
        FileItem(url: URL(fileURLWithPath: path), isDirectory: false, children: nil)
    }

    func testNameIsLastPathComponent() {
        XCTAssertEqual(file("/tmp/notes/todo.md").name, "todo.md")
    }

    func testIconForDirectory() {
        let dir = FileItem(url: URL(fileURLWithPath: "/tmp/notes"), isDirectory: true, children: [])
        XCTAssertEqual(dir.icon, .folder)
    }

    func testIconForMarkdownExtensions() {
        XCTAssertEqual(file("/tmp/a.md").icon, .documentText)
        XCTAssertEqual(file("/tmp/a.markdown").icon, .documentText)
        XCTAssertEqual(file("/tmp/a.MD").icon, .documentText)
    }

    func testIconForPlainText() {
        XCTAssertEqual(file("/tmp/a.txt").icon, .document)
    }

    func testIconForUnknownExtension() {
        XCTAssertEqual(file("/tmp/a.pdf").icon, .document)
    }

    func testEqualityIgnoresIdentity() {
        let a = file("/tmp/a.md")
        let b = file("/tmp/a.md")
        XCTAssertEqual(a, b)
    }

    func testInequalityByURL() {
        XCTAssertNotEqual(file("/tmp/a.md"), file("/tmp/b.md"))
    }

    func testSortOrderHasAllCases() {
        XCTAssertEqual(FileSortOrder.allCases.count, 3)
        XCTAssertEqual(FileSortOrder.name.rawValue, "Name")
    }
}
