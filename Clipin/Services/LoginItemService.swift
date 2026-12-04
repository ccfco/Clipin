import Foundation

/// 登录自启用自建 LaunchAgent，而不是 SMAppService。
///
/// 自启必须携带 `--login-launch` 参数，App 才能区分「登录拉起」与「用户打开」：
/// `NSApp.isActive` 对 LSUIElement 恒为 false，`kAEOpenApplication` 事件两种来源
/// 都会触发，没有其他可靠信号。
///
/// plist 只写不 bootstrap：bootstrap 会在 RunAtLoad 下立刻再启动一个实例；
/// launchd 下次登录时自然加载该目录。
enum LoginItemService {
    static let loginArgument = "--login-launch"
    static let label = "com.ccfco.Clipin.login"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents")
            .appendingPathComponent("com.ccfco.Clipin.login.plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    /// 当前进程是否由登录项拉起（带 `--login-launch`）。
    static var launchedAtLogin: Bool {
        CommandLine.arguments.contains(loginArgument)
    }

    static func makePlist(binaryPath: String) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": [binaryPath, loginArgument],
            "RunAtLoad": true,
        ]
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try write()
        } else if isEnabled {
            try FileManager.default.removeItem(at: plistURL)
        }
    }

    private static func write() throws {
        guard let binary = Bundle.main.executableURL else {
            throw LoginItemError.missingExecutable
        }
        let data = try PropertyListSerialization.data(
            fromPropertyList: makePlist(binaryPath: binary.path),
            format: .xml,
            options: 0
        )
        try FileManager.default.createDirectory(
            at: plistURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: plistURL, options: .atomic)
    }

    enum LoginItemError: LocalizedError {
        case missingExecutable

        var errorDescription: String? {
            NSLocalizedString(
                "Clipin could not locate its executable for login launch.",
                comment: ""
            )
        }
    }
}