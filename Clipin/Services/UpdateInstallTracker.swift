import Foundation

/// 更新自动下载的纯状态机。Service 只负责 I/O（触发 Sparkle、保存安装闭包），
/// 状态转移集中在这里，便于用单测钉住失败回退与版本脱钩。
struct UpdateInstallTracker: Equatable {
    enum State: Equatable {
        case idle
        case downloading
        case ready(version: String)
    }

    private(set) var state: State = .idle

    var isReady: Bool {
        if case .ready = state { return true }
        return false
    }

    var readyVersion: String? {
        if case let .ready(version) = state { return version }
        return nil
    }

    /// 只有 idle 才能开始新一轮后台下载。
    mutating func beginDownload() -> Bool {
        guard state == .idle else { return false }
        state = .downloading
        return true
    }

    /// 下载完成回调只推进状态；开始阶段的 downloading 可能先于首个回调。
    mutating func noteDownloaded() {
        if case .idle = state {
            state = .downloading
        }
    }

    mutating func noteReady(version: String) {
        state = .ready(version: version)
    }

    /// 任何一轮 Sparkle 会话真正结束（含安装失败/abort）都回到 idle，
    /// 让下一轮检测可以重新下载，避免状态永久卡死。
    mutating func finish() {
        state = .idle
    }
}
