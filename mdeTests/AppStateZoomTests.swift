import XCTest
@testable import MDE

final class AppStateZoomTests: XCTestCase {
    func testZoomInIsClampedToMax() {
        let state = AppState()
        for _ in 0..<50 { state.zoomIn() }
        XCTAssertLessThanOrEqual(state.zoomLevel, 3.0)
    }

    func testZoomOutIsClampedToMin() {
        let state = AppState()
        for _ in 0..<50 { state.zoomOut() }
        XCTAssertGreaterThanOrEqual(state.zoomLevel, 0.5)
    }

    func testZoomResetReturnsToOne() {
        let state = AppState()
        state.zoomIn()
        state.zoomReset()
        XCTAssertEqual(state.zoomLevel, 1.0, accuracy: 0.0001)
    }
}
