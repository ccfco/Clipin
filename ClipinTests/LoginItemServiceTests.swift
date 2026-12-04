import XCTest
@testable import Clipin

final class LoginItemServiceTests: XCTestCase {
    /// plist 必须随 bundle 落在 Contents/Library/LaunchAgents，SMAppService.agent 才能注册。
    func testBundleShipsLaunchAgentPlist() {
        let url = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LaunchAgents/\(LoginItemService.plistName)")
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: url.path),
            "missing \(url.path)"
        )
    }

    /// plist 必须带 --login-launch 且 RunAtLoad——App 靠该参数区分登录拉起与用户打开。
    func testPlistCarriesLoginArgumentAndRunsAtLoad() throws {
        let url = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LaunchAgents/\(LoginItemService.plistName)")
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        let args = try XCTUnwrap(plist["ProgramArguments"] as? [String])
        XCTAssertEqual(args.last, LoginItemService.loginArgument)
        XCTAssertEqual(plist["RunAtLoad"] as? Bool, true)
    }

    /// 测试进程不是登录项拉起，launchedAtLogin 必须为 false。
    func testTestProcessIsNotLoginLaunch() {
        XCTAssertFalse(LoginItemService.launchedAtLogin)
    }
}