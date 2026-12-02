import XCTest
@testable import Clipin

final class UpdateInstallTrackerTests: XCTestCase {
    func testStartsIdle() {
        let tracker = UpdateInstallTracker()
        XCTAssertEqual(tracker.state, .idle)
        XCTAssertNil(tracker.readyVersion)
        XCTAssertFalse(tracker.isReady)
    }

    func testBeginDownloadOnlyFromIdle() {
        var tracker = UpdateInstallTracker()
        XCTAssertTrue(tracker.beginDownload())
        XCTAssertEqual(tracker.state, .downloading)
        XCTAssertFalse(tracker.beginDownload(), "下载中不能重复发起")

        tracker.noteReady(version: "1.2.3")
        XCTAssertFalse(tracker.beginDownload(), "已就绪时不能重新下载")
    }

    func testDownloadedFromIdleAdvances() {
        var tracker = UpdateInstallTracker()
        tracker.noteDownloaded()
        XCTAssertEqual(tracker.state, .downloading)
    }

    func testReadyCarriesDownloadedVersion() {
        var tracker = UpdateInstallTracker()
        tracker.beginDownload()
        tracker.noteDownloaded()
        tracker.noteReady(version: "0.1.24")

        XCTAssertEqual(tracker.state, .ready(version: "0.1.24"))
        XCTAssertEqual(tracker.readyVersion, "0.1.24")
        XCTAssertTrue(tracker.isReady)
    }

    func testFinishResetsReadyAndAllowsNextDownload() {
        var tracker = UpdateInstallTracker()
        tracker.beginDownload()
        tracker.noteReady(version: "0.1.24")
        tracker.finish()

        XCTAssertEqual(tracker.state, .idle)
        XCTAssertNil(tracker.readyVersion)
        XCTAssertTrue(tracker.beginDownload(), "失败/结束后必须允许下一轮下载")
    }
}
