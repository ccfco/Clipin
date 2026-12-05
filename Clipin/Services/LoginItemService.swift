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

    /// 三态：`.requiresApproval` 是「已注册但用户撤销了同意」，
    /// 与「从未开启」语义不同——前者不能靠再次 register 恢复。
    enum State: Equatable {
        case enabled
        case requiresApproval
        case disabled
    }

    enum LoginItemError: LocalizedError {
        case requiresApproval

        var errorDescription: String? {
            switch self {
            case .requiresApproval:
                NSLocalizedString(
                    "Clipin is waiting for approval in System Settings. Turn it back on there to start at login.",
                    comment: ""
                )
            }
        }
    }

    private static var service: SMAppService {
        SMAppService.agent(plistName: plistName)
    }

    static var state: State {
        switch service.status {
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        default: return .disabled
        }
    }

    static var isEnabled: Bool { state == .enabled }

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
            switch status {
            case .enabled:
                return
            case .requiresApproval:
                // 用户撤销过同意：register() 只会返回 AlreadyRegistered / LaunchDeniedByUser，
                // 必须引导用户回系统设置重新批准，不能在这里重复注册。
                throw LoginItemError.requiresApproval
            default:
                try service.register()
            }
        } else {
            guard status != .notRegistered else { return }
            try service.unregister()
        }
    }
}

/// 旧登录项迁移决策。纯函数，便于单测钉住「用户撤销的同意不能被迁移重新打开」。
enum LoginItemMigration {
    enum Action: Equatable {
        case none
        case cleanupOnly
        case enableAgent
    }

    static func action(
        legacyEnabled: Bool,
        legacyRequiresApproval: Bool,
        hadStrayPlist: Bool
    ) -> Action {
        if legacyEnabled || hadStrayPlist {
            return .enableAgent
        }
        if legacyRequiresApproval {
            return .cleanupOnly
        }
        return .none
    }
}