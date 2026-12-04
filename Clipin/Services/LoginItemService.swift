import Foundation
import ServiceManagement

/// 登录自启。用 `SMAppService.agent` 注册 bundle 内 LaunchAgent：
/// 登录项由系统统一管理（系统设置可见），`ProgramArguments` 可带 `--login-launch`。
///
/// 该参数是区分「登录拉起」与「用户打开」的唯一可靠信号：
/// `NSApp.isActive` 对 LSUIElement 恒为 false，`kAEOpenApplication` 两种来源都会触发。
enum LoginItemService {
    static let loginArgument = "--login-launch"
    static let plistName = "com.ccfco.Clipin.login.plist"

    private static var service: SMAppService {
        SMAppService.agent(plistName: plistName)
    }

    static var isEnabled: Bool {
        service.status == .enabled
    }

    /// 当前进程是否由登录项拉起（带 `--login-launch`）。
    static var launchedAtLogin: Bool {
        CommandLine.arguments.contains(loginArgument)
    }

    static func setEnabled(_ enabled: Bool) throws {
        let status = service.status
        ClipinLog.settings.info(
            "登录项设置 enabled=\(enabled, privacy: .public) status=\(status.rawValue, privacy: .public)"
        )
        if enabled {
            guard status != .enabled else { return }
            try service.register()
        } else {
            guard status != .notRegistered else { return }
            try service.unregister()
        }
    }
}