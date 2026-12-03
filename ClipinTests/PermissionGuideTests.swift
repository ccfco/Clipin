import XCTest
@testable import Clipin

final class PermissionGuideTests: XCTestCase {
    func testStatusTextReflectsGrantedState() {
        XCTAssertEqual(PermissionGuideCopy.statusText(granted: true), "Granted")
        XCTAssertEqual(PermissionGuideCopy.statusText(granted: false), "Pending")
    }

    func testPrimaryTitleReflectsGrantedState() {
        XCTAssertEqual(PermissionGuideCopy.primaryTitle(granted: true), "Permission Granted")
        XCTAssertEqual(PermissionGuideCopy.primaryTitle(granted: false), "Open System Settings")
    }

    func testStaggerDelayIsZeroWhenReduceMotion() {
        XCTAssertEqual(PermissionGuideCopy.staggerDelay(index: 2, reduceMotion: true), 0)
    }

    func testStaggerDelayIncrementsByStep() {
        let first = PermissionGuideCopy.staggerDelay(index: 0, reduceMotion: false)
        let third = PermissionGuideCopy.staggerDelay(index: 2, reduceMotion: false)
        XCTAssertEqual(third - first, 0.2, accuracy: 0.001)
    }
}
