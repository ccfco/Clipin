import XCTest
@testable import Clipin

final class LoginItemServiceTests: XCTestCase {
    /// 登录项必须带 `--login-launch` 且 RunAtLoad——App 靠该参数区分登录拉起与用户打开。
    func testPlistCarriesLoginArgumentAndRunsAtLoad() {
        let binary = "/Applications/Clipin.app/Contents/MacOS/Clipin"
        let plist = LoginItemService.makePlist(binaryPath: binary)

        XCTAssertEqual(plist["Label"] as? String, LoginItemService.label)
        XCTAssertEqual(
            plist["ProgramArguments"] as? [String],
            [binary, LoginItemService.loginArgument]
        )
        XCTAssertEqual(plist["RunAtLoad"] as? Bool, true)
    }

    /// 测试进程不是登录项拉起，launchedAtLogin 必须为 false。
    func testTestProcessIsNotLoginLaunch() {
        XCTAssertFalse(LoginItemService.launchedAtLogin)
    }
}