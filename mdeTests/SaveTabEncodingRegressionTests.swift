import XCTest
@testable import MDE

final class SaveTabEncodingRegressionTests: XCTestCase {
    private func withState(_ body: (AppState, URL) throws -> Void) throws {
        let defaults = UserDefaults.standard
        let keys = ["recentFiles", "autoSaveOnSwitch", "confirmCloseEditedTab", "restoreTabsOnLaunch", "defaultEditorMode", "savedOpenTabs", "savedActiveTab"]
        let original = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, original) {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let state = AppState()
        state.restoreTabsOnLaunch = false
        state.autoSaveOnSwitch = false
        state.confirmCloseEditedTab = false
        state.activeEditorMode = 1 // Avoid the editor flush notification path.
        try body(state, root)
    }

    private func open(_ name: String, data: Data, state: AppState, root: URL) throws -> OpenTab {
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        state.openInTab(FileItem(url: url, isDirectory: false, children: nil))
        return try XCTUnwrap(state.openTabs.last)
    }

    func testKoreanUTF8SaveClearsEditedState() throws {
        try withState { state, root in
            let tab = try open("korean.md", data: Data("안녕하세요\n".utf8), state: state, root: root)
            XCTAssertEqual(state.currentContent, "안녕하세요\n")
            XCTAssertEqual(tab.encoding, .utf8)
            state.currentContent = "수정한 내용\n"
            state.isEdited = true
            var saved: Bool?
            state.saveCurrentFile { saved = $0 }
            XCTAssertEqual(saved, true)
            XCTAssertEqual(try Data(contentsOf: tab.file.url), Data("수정한 내용\n".utf8))
            XCTAssertFalse(state.isEdited)
            XCTAssertFalse(try XCTUnwrap(state.openTabs.first).isEdited)
        }
    }

    func testUTF8BOMSurvivesOpeningAndSaving() throws {
        try withState { state, root in
            let bytes = Data([0xef, 0xbb, 0xbf]) + Data("한글\n".utf8)
            let tab = try open("bom.md", data: bytes, state: state, root: root)
            XCTAssertEqual(tab.encoding, .utf8)
            var saved: Bool?
            state.saveCurrentFile { saved = $0 }
            XCTAssertEqual(saved, true)
            XCTAssertEqual(try Data(contentsOf: tab.file.url), bytes)
        }
    }

    func testTabsKeepIndependentContentAcrossSwitchAndClose() throws {
        try withState { state, root in
            let first = try open("first.md", data: Data("첫째".utf8), state: state, root: root)
            state.currentContent = "첫째 수정"
            state.isEdited = true
            let second = try open("second.md", data: Data("둘째".utf8), state: state, root: root)
            XCTAssertEqual(state.currentContent, "둘째")
            state.currentContent = "둘째 수정"
            state.isEdited = true
            state.switchToTab(first)
            XCTAssertEqual(state.currentContent, "첫째 수정")
            XCTAssertTrue(state.isEdited)
            state.switchToTab(second)
            XCTAssertEqual(state.currentContent, "둘째 수정")
            var saved: Bool?
            state.saveCurrentFile { saved = $0 }
            XCTAssertEqual(saved, true)
            let active = try XCTUnwrap(state.openTabs.first { $0.id == second.id })
            state.closeTab(active)
            XCTAssertEqual(state.activeTabId, first.id)
            XCTAssertEqual(state.currentContent, "첫째 수정")
            XCTAssertTrue(state.isEdited)
            XCTAssertEqual(try String(contentsOf: second.file.url, encoding: .utf8), "둘째 수정")
            XCTAssertEqual(try String(contentsOf: first.file.url, encoding: .utf8), "첫째")
        }
    }
}
