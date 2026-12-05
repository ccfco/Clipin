import XCTest
@testable import Clipin

final class LoginItemServiceTests: XCTestCase {
    private var plistURL: URL {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LaunchAgents/\(LoginItemService.plistName)")
    }

    private var plist: [String: Any] {
        get throws {
            let data = try Data(contentsOf: plistURL)
            return try XCTUnwrap(
                PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            )
        }
    }

    /// plist 必须随 bundle 落在 Contents/Library/LaunchAgents，SMAppService.agent 才能注册。
    func testBundleShipsLaunchAgentPlist() {
        XCTAssertTrue(FileManager.default.fileExists(atPath: plistURL.path), "missing \(plistURL.path)")
    }

    /// 必须用 BundleProgram 相对路径：绝对路径在 App 被移动后静默失效。
    func testPlistUsesBundleRelativeProgram() throws {
        let plist = try plist
        XCTAssertEqual(plist["BundleProgram"] as? String, "Contents/MacOS/Clipin")
        XCTAssertNil(plist["Program"], "BundleProgram 已指定可执行文件，不能再写绝对路径 Program")
    }

    /// plist 必须带 --login-launch 且 RunAtLoad——App 靠该参数区分登录拉起与用户打开。
    func testPlistCarriesLoginArgumentAndRunsAtLoad() throws {
        let plist = try plist
        let args = try XCTUnwrap(plist["ProgramArguments"] as? [String])
        XCTAssertEqual(args.last, LoginItemService.loginArgument)
        XCTAssertEqual(plist["RunAtLoad"] as? Bool, true)
    }

    /// 测试进程不是登录项拉起，launchedAtLogin 必须为 false。
    func testTestProcessIsNotLoginLaunch() {
        XCTAssertFalse(LoginItemService.launchedAtLogin)
    }

    func testMigrationEnablesAgentForPreviouslyEnabledUser() {
        XCTAssertEqual(
            LoginItemMigration.action(
                legacyEnabled: true,
                legacyRequiresApproval: false,
                hadStrayPlist: false
            ),
            .enableAgent
        )
    }

    func testMigrationNeverReopensRevokedConsent() {
        XCTAssertEqual(
            LoginItemMigration.action(
                legacyEnabled: false,
                legacyRequiresApproval: true,
                hadStrayPlist: false
            ),
            .cleanupOnly
        )
    }

    func testMigrationEnablesAgentForStrayPlist() {
        XCTAssertEqual(
            LoginItemMigration.action(
                legacyEnabled: false,
                legacyRequiresApproval: false,
                hadStrayPlist: true
            ),
            .enableAgent
        )
    }

    func testMigrationDoesNothingForCleanInstall() {
        XCTAssertEqual(
            LoginItemMigration.action(
                legacyEnabled: false,
                legacyRequiresApproval: false,
                hadStrayPlist: false
            ),
            .none
        )
    }
}