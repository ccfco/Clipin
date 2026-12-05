import Combine
import Foundation
import ServiceManagement

enum AppLanguage: String, CaseIterable {
    case system       = "system"
    case english      = "en"
    case simplifiedCN = "zh-Hans"

    var displayName: String {
        switch self {
        case .system:       return NSLocalizedString("System Default", comment: "")
        // 语言名固定用母语名（endonym），不随界面语言翻译——与 macOS 系统设置语言列表一致。
        case .english:      return "English"
        case .simplifiedCN: return "简体中文"
        }
    }

    /// AppleLanguages 数组的实际值，nil 表示删除 key（跟随系统）
    var appleLanguagesValue: [String]? {
        switch self {
        case .system:       return nil
        case .english:      return ["en"]
        case .simplifiedCN: return ["zh-Hans"]
        }
    }
}

enum AppearanceOverride: String, CaseIterable {
    case system = "system"
    case light  = "light"
    case dark   = "dark"

    var displayName: String {
        switch self {
        case .system: return NSLocalizedString("System", comment: "")
        case .light:  return NSLocalizedString("Light", comment: "")
        case .dark:   return NSLocalizedString("Dark", comment: "")
        }
    }
}

/// 浏览模式。`.pinned` 的用户可见语义是「收藏」（永久保留 + 优先展示），
/// 内部沿用 pinned 命名以兼容 DB / 归档 / 设置 key。
enum LauncherBrowseMode: String, CaseIterable {
    case all
    case pinned
    case text
    case image
    case file
    case url

    var displayName: String {
        switch self {
        case .all:
            return NSLocalizedString("All", comment: "")
        case .pinned:
            return NSLocalizedString("Favorites", comment: "")
        case .text:
            return NSLocalizedString("Text", comment: "")
        case .image:
            return NSLocalizedString("Images", comment: "")
        case .file:
            return NSLocalizedString("Files", comment: "")
        case .url:
            return NSLocalizedString("URLs", comment: "")
        }
    }

    var systemImageName: String {
        switch self {
        case .all:    return "line.3.horizontal.decrease"
        case .pinned: return "star.fill"
        case .text:   return "doc.text"
        case .image:  return "photo"
        case .file:   return "folder"
        case .url:    return "link"
        }
    }

    var isTypeFilter: Bool { typeFilter != nil }

    /// Tab 循环与类型菜单的默认顺序：All 里绝大多数条目是文本，Text 放最后，
    /// 图片/文件/链接这些真正能缩小范围的筛选先出现。用户可在设置里重排。
    static let defaultFilterCycleOrder: [LauncherBrowseMode] = [.image, .file, .url, .text]

    /// 只保留四个类型筛选、去重，并补齐缺失项——持久化数据损坏或枚举演进时
    /// 循环仍有完整的一组模式，不会因为少一项而跳错档。
    static func normalizedFilterOrder(_ order: [LauncherBrowseMode]) -> [LauncherBrowseMode] {
        var seen = Set<LauncherBrowseMode>()
        var result: [LauncherBrowseMode] = []
        for mode in order where mode.isTypeFilter && seen.insert(mode).inserted {
            result.append(mode)
        }
        for mode in defaultFilterCycleOrder where seen.insert(mode).inserted {
            result.append(mode)
        }
        return result
    }

    /// All 固定第一；Pinned 是独立浏览视图，不参与 Tab 循环，避免搜索态降级成
    /// All 后出现「按 Tab 视觉无变化」的空转档。
    static func filterCycleModes(order: [LauncherBrowseMode]) -> [LauncherBrowseMode] {
        [.all] + normalizedFilterOrder(order)
    }

    var typeFilter: ClipType? {
        switch self {
        case .all, .pinned:
            return nil
        case .text:
            return .text
        case .image:
            return .image
        case .file:
            return .file
        case .url:
            return .url
        }
    }

    var isPinnedOnly: Bool { self == .pinned }

    init(typeFilter: ClipType?) {
        switch typeFilter {
        case .text:
            self = .text
        case .image:
            self = .image
        case .file:
            self = .file
        case .url:
            self = .url
        case nil:
            self = .all
        @unknown default:
            self = .all
        }
    }
}

enum PinnedItemsPresentation: String, CaseIterable {
    case mixed
    case topSection
    case pinnedOnlyView

    var displayName: String {
        switch self {
        case .mixed:
            return NSLocalizedString("Mixed with recent items", comment: "")
        case .topSection:
            return NSLocalizedString("Separate favorites section", comment: "")
        case .pinnedOnlyView:
            return NSLocalizedString("Only in favorites view", comment: "")
        }
    }
}

enum LauncherDefaultView: String, CaseIterable {
    case allItems
    case pinnedItems
    case rememberLastView

    var displayName: String {
        switch self {
        case .allItems:
            return NSLocalizedString("All Items", comment: "")
        case .pinnedItems:
            return NSLocalizedString("Favorites", comment: "")
        case .rememberLastView:
            return NSLocalizedString("Remember Last View", comment: "")
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    private static let currentOnboardingVersion = 1

    private enum OnboardingCohort: String {
        case newInstall
        case legacyInstall
    }

    @Published var retentionDays: Int {
        didSet {
            // 0 = 永久保留，否则最少 1 天
            let clamped = retentionDays <= 0 ? 0 : max(1, retentionDays)
            guard retentionDays == clamped else {
                retentionDays = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.retentionDays)
        }
    }

    @Published var maxHistoryItems: Int {
        didSet {
            // 0 = 不限数量，否则最少 50
            let clamped = maxHistoryItems <= 0 ? 0 : max(50, maxHistoryItems)
            guard maxHistoryItems == clamped else {
                maxHistoryItems = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.maxHistoryItems)
        }
    }

    @Published var shortcut: HotKeyShortcut {
        didSet {
            guard let data = try? encoder.encode(shortcut) else { return }
            defaults.set(data, forKey: Keys.shortcut)
        }
    }
    @Published private(set) var shortcutRegistrationNote: String?

    /// 是否用 Apple Intelligence 为条目生成语义标签（本机模型，内容不出设备）。
    /// 默认开启：标签是纯派生数据，不改变采集/存储语义；模型不可用时服务自动跳过。
    @Published var aiTaggingEnabled: Bool {
        didSet { defaults.set(aiTaggingEnabled, forKey: Keys.aiTaggingEnabled) }
    }

    /// 是否跳过 TransientType / AutoGeneratedType 的剪贴板内容（降噪）。
    /// 注意：ConcealedType（密码管理器）始终跳过，不受此开关影响。
    @Published var skipTransientContent: Bool {
        didSet { defaults.set(skipTransientContent, forKey: Keys.skipTransientContent) }
    }

    /// 因 skipTransientContent / concealed 而被跳过的剪贴板写入累计次数——
    /// Privacy tab 用它显示"过滤器在工作"的证据。
    /// 不区分 transient vs concealed 类型：用户视角只关心"屏蔽了多少噪声"。
    /// 持久化跨重启，不可重置（重置等于"丢失隐私统计信息"的负向价值，无必要）。
    @Published private(set) var noiseSkippedTotal: Int {
        didSet { defaults.set(noiseSkippedTotal, forKey: Keys.noiseSkippedTotal) }
    }

    /// 由 ClipboardMonitor 在 shouldPersistContents 返回 false 时调用。
    /// 必须在 MainActor 上调，调用方已是 @MainActor。
    func incrementNoiseSkipped() {
        noiseSkippedTotal &+= 1
    }

    @Published var autoBackupEnabled: Bool {
        didSet { defaults.set(autoBackupEnabled, forKey: Keys.autoBackupEnabled) }
    }

    /// 用户选择的备份文件夹绝对路径，nil 表示未配置
    @Published var autoBackupFolderPath: String? {
        didSet { defaults.set(autoBackupFolderPath, forKey: Keys.autoBackupFolderPath) }
    }

    @Published var autoBackupInterval: AutoBackupInterval {
        didSet { defaults.set(autoBackupInterval.rawValue, forKey: Keys.autoBackupInterval) }
    }

    /// 用户已确认过"自动备份会把全部历史以原始内容写入磁盘/iCloud"的隐私说明。
    /// 用 Bool 而非计数：这是一次性 sheet，用户点过"我了解"就不再打扰。
    @Published var autoBackupFirstSetupNoticeShown: Bool {
        didSet { defaults.set(autoBackupFirstSetupNoticeShown, forKey: Keys.autoBackupFirstSetupNoticeShown) }
    }

    @Published var appearanceOverride: AppearanceOverride {
        didSet { defaults.set(appearanceOverride.rawValue, forKey: Keys.appearanceOverride) }
    }

    @Published var appLanguage: AppLanguage {
        didSet {
            if let langs = appLanguage.appleLanguagesValue {
                defaults.set(langs, forKey: "AppleLanguages")
            } else {
                defaults.removeObject(forKey: "AppleLanguages")
            }
            defaults.set(appLanguage.rawValue, forKey: Keys.appLanguage)
        }
    }

    @Published var rememberPanelPosition: Bool {
        didSet { defaults.set(rememberPanelPosition, forKey: Keys.rememberPanelPosition) }
    }

    /// 在终端中粘贴图片时使用 Ctrl+V（部分 TUI 如 Claude Code 需要），默认关闭
    @Published var useCtrlVInTerminalForImages: Bool {
        didSet { defaults.set(useCtrlVInTerminalForImages, forKey: Keys.useCtrlVInTerminalForImages) }
    }

    /// URL 条目自动抓取页面标题：默认开启，关闭后预览仅显示原始 URL 与解析后字段。
    /// 用户复制内网管理后台/webhook 链接到 Clipin 后，只是"选中预览"就自动 GET 会触发管理动作、
    /// 消费 token、或污染审计日志——给用户一个全局开关把自动抓取彻底关掉，
    /// 同时内置硬性黑名单（webhook 路径 / token query）即便开启也跳过。
    /// 注意：私网/回环地址不在黑名单内（本机开发页、内网自托管页是剪贴板常见内容，
    /// 按 host 一刀切会误杀正常预览）——这类地址的拦截靠用户手动关此全局开关。
    @Published var urlPreviewAutoFetch: Bool {
        didSet { defaults.set(urlPreviewAutoFetch, forKey: Keys.urlPreviewAutoFetch) }
    }

    /// URL 预览的「截图兜底」：前面 og:image / 图片直链都拿不到时，用离屏 WKWebView 渲染页面截图。
    /// 默认开启——它是 SPA（飞书/钉钉文档）/ 本地 file:// / 内网页面唯一能拿到真容的途径。
    /// 但 WKWebView 会执行页面 JS、加载第三方资源，隐私暴露面比纯抓 HTML 大（cookie 用内存态
    /// 不落盘，token/webhook 黑名单仍前置拦截），所以给用户一个独立开关可彻底关掉。
    /// 依赖 urlPreviewAutoFetch：自动抓取整体关闭时截图也不触发。
    @Published var urlPreviewScreenshot: Bool {
        didSet { defaults.set(urlPreviewScreenshot, forKey: Keys.urlPreviewScreenshot) }
    }

    @Published var pinnedItemsPresentation: PinnedItemsPresentation {
        didSet { defaults.set(pinnedItemsPresentation.rawValue, forKey: Keys.pinnedItemsPresentation) }
    }

    @Published var launcherDefaultView: LauncherDefaultView {
        didSet { defaults.set(launcherDefaultView.rawValue, forKey: Keys.launcherDefaultView) }
    }

    /// Tab 循环 / 筛选菜单里四个类型筛选的先后顺序。All 永远第一、Pinned 独立，
    /// 不存进这个数组；写入前统一走 normalizedFilterOrder 保证完整且无重复。
    @Published var filterCycleOrder: [LauncherBrowseMode] {
        didSet {
            // 任何赋值（含设置页重排、未来外部写入）都先收敛到「四个类型各一次」，
            // 避免残缺顺序让 Tab 循环跳档。didSet 内自赋值不会再次触发观察器，
            // 所以落盘必须用归一化后的值，不能依赖修正后的递归回调。
            let normalized = LauncherBrowseMode.normalizedFilterOrder(filterCycleOrder)
            if normalized != filterCycleOrder {
                filterCycleOrder = normalized
            }
            defaults.set(normalized.map(\.rawValue), forKey: Keys.filterCycleOrder)
        }
    }

    @Published private(set) var lastLauncherBrowseMode: LauncherBrowseMode {
        didSet { defaults.set(lastLauncherBrowseMode.rawValue, forKey: Keys.lastLauncherBrowseMode) }
    }

    /// 富文本粘贴保留格式的教育性提示已展示次数。
    /// 用计数而非 Bool：首次粘贴富文本时提示"格式已保留"，展示 3 次后永久静默，
    /// 避免对已经理解该行为的用户持续打扰。
    @Published var richPasteNoticeCountSeen: Int {
        didSet { defaults.set(richPasteNoticeCountSeen, forKey: Keys.richPasteNoticeCountSeen) }
    }

    @Published private(set) var launchAtLoginEnabled = false
    @Published private(set) var launchAtLoginNote: String?

    /// 首次引导版本。用版本号而不是 Bool，后续若需要重做 onboarding 可平滑升级。
    private(set) var onboardingVersion: Int
    /// 首次看到 onboarding 功能时的安装归类。
    /// 只在第一次判定时计算一次，避免真正的新用户因为首启已创建本地存储而在下次启动被误判成老用户。
    private var onboardingCohort: OnboardingCohort?

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()

    private enum Keys {
        static let retentionDays = "settings.retentionDays"
        static let maxHistoryItems = "settings.maxHistoryItems"
        static let shortcut = "settings.shortcut"
        static let skipTransientContent = "settings.skipTransientContent"
        static let aiTaggingEnabled = "settings.aiTaggingEnabled"
        static let autoBackupEnabled = "settings.autoBackupEnabled"
        static let autoBackupFolderPath = "settings.autoBackupFolderPath"
        static let autoBackupInterval = "settings.autoBackupInterval"
        static let autoBackupFirstSetupNoticeShown = "settings.autoBackupFirstSetupNoticeShown"
        static let appearanceOverride = "settings.appearanceOverride"
        static let appLanguage = "settings.appLanguage"
        static let rememberPanelPosition = "settings.rememberPanelPosition"
        static let useCtrlVInTerminalForImages = "settings.useCtrlVInTerminalForImages"
        static let urlPreviewAutoFetch = "settings.urlPreviewAutoFetch"
        static let urlPreviewScreenshot = "settings.urlPreviewScreenshot"
        static let pinnedItemsPresentation = "settings.pinnedItemsPresentation"
        static let launcherDefaultView = "settings.launcherDefaultView"
        static let filterCycleOrder = "settings.filterCycleOrder"
        static let lastLauncherBrowseMode = "settings.lastLauncherBrowseMode"
        static let richPasteNoticeCountSeen = "settings.richPasteNoticeCountSeen"
        static let onboardingVersion = "settings.onboardingVersion"
        static let onboardingCohort = "settings.onboardingCohort"
        static let noiseSkippedTotal = "settings.noiseSkippedTotal"
    }

    /// 老用户迁移信号：任意一个 key 已存在，就说明这个安装已经被实际使用过，不应突然弹欢迎页。
    private static let legacyInstallKeys: [String] = [
        Keys.retentionDays,
        Keys.maxHistoryItems,
        Keys.shortcut,
        Keys.skipTransientContent,
        Keys.autoBackupEnabled,
        Keys.autoBackupFolderPath,
        Keys.autoBackupInterval,
        Keys.appearanceOverride,
        Keys.appLanguage,
        Keys.rememberPanelPosition,
        Keys.useCtrlVInTerminalForImages,
        Keys.pinnedItemsPresentation,
        Keys.launcherDefaultView,
        Keys.lastLauncherBrowseMode,
        "panel.savedOriginX",
        "panel.savedOriginY",
        "autoBackup.lastBackupAt",
    ]

    /// `defaults` 默认 `.standard`，production 的 `shared` 走这条。单元测试可注入独立
    /// suite，让测试实例与 production `shared` 读写不同 UserDefaults domain——避免测试
    /// 改全局备份设置唤醒 app-hosted 进程里 production 的 `AutoBackupService.shared` sink。
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let decoder = JSONDecoder()
        let storedRetention = defaults.object(forKey: Keys.retentionDays) as? Int ?? 30
        let storedMaxItems = defaults.object(forKey: Keys.maxHistoryItems) as? Int ?? 500
        let storedShortcut = defaults.data(forKey: Keys.shortcut)
            .flatMap { try? decoder.decode(HotKeyShortcut.self, from: $0) }
            ?? .default
        // 历史迁移（就近落点原则）：
        // - "monthly" (v1)  → .weekly：v2 移除 monthly，保持"低频"语义
        // - "onChange" (v2/v3) → .daily：v4 移除 onChange——onChange 的"两层节流"
        //   只是把事件触发硬塞进周期模型的胶水，单层 hourly/daily/weekly 表达力更直白；
        //   onChange 老用户多半是想要"实时感"，落到 daily 而非 hourly 更保守、不踩流量雷
        // 全新用户默认 .daily：备份语义是"保险"，daily 在流量/丢失风险之间是合适中间点。
        let storedRawInterval = defaults.string(forKey: Keys.autoBackupInterval)
        let storedInterval: AutoBackupInterval = {
            if storedRawInterval == "monthly" { return .weekly }
            if storedRawInterval == "onChange" { return .daily }
            if let raw = storedRawInterval, let parsed = AutoBackupInterval(rawValue: raw) {
                return parsed
            }
            return .daily
        }()
        let storedAppearance = defaults.string(forKey: Keys.appearanceOverride)
            .flatMap { AppearanceOverride(rawValue: $0) } ?? .system
        let storedAppLanguage = defaults.string(forKey: Keys.appLanguage)
            .flatMap { AppLanguage(rawValue: $0) } ?? .system
        let storedPinnedItemsPresentation = defaults.string(forKey: Keys.pinnedItemsPresentation)
            .flatMap { PinnedItemsPresentation(rawValue: $0) } ?? .mixed
        let storedLauncherDefaultView = defaults.string(forKey: Keys.launcherDefaultView)
            .flatMap { LauncherDefaultView(rawValue: $0) } ?? .allItems
        let storedFilterCycleOrder = (defaults.array(forKey: Keys.filterCycleOrder) as? [String])
            .map { $0.compactMap(LauncherBrowseMode.init(rawValue:)) }
            .map(LauncherBrowseMode.normalizedFilterOrder)
            ?? LauncherBrowseMode.defaultFilterCycleOrder
        let storedLastLauncherBrowseMode = defaults.string(forKey: Keys.lastLauncherBrowseMode)
            .flatMap { LauncherBrowseMode(rawValue: $0) } ?? .all
        let storedOnboardingVersion = defaults.object(forKey: Keys.onboardingVersion) as? Int ?? 0
        let storedOnboardingCohort = defaults.string(forKey: Keys.onboardingCohort)
            .flatMap { OnboardingCohort(rawValue: $0) }

        self.retentionDays = storedRetention
        self.maxHistoryItems = storedMaxItems
        self.shortcut = storedShortcut
        self.skipTransientContent = defaults.object(forKey: Keys.skipTransientContent) as? Bool ?? false
        self.aiTaggingEnabled = defaults.object(forKey: Keys.aiTaggingEnabled) as? Bool ?? true
        self.noiseSkippedTotal = defaults.integer(forKey: Keys.noiseSkippedTotal)
        self.autoBackupEnabled = defaults.bool(forKey: Keys.autoBackupEnabled)
        self.autoBackupFolderPath = defaults.string(forKey: Keys.autoBackupFolderPath)
        self.autoBackupInterval = storedInterval
        self.autoBackupFirstSetupNoticeShown = defaults.bool(forKey: Keys.autoBackupFirstSetupNoticeShown)
        self.appearanceOverride = storedAppearance
        self.appLanguage = storedAppLanguage
        self.rememberPanelPosition = defaults.object(forKey: Keys.rememberPanelPosition) as? Bool ?? false
        self.useCtrlVInTerminalForImages = defaults.object(forKey: Keys.useCtrlVInTerminalForImages) as? Bool ?? false
        self.urlPreviewAutoFetch = defaults.object(forKey: Keys.urlPreviewAutoFetch) as? Bool ?? true
        self.urlPreviewScreenshot = defaults.object(forKey: Keys.urlPreviewScreenshot) as? Bool ?? true
        self.pinnedItemsPresentation = storedPinnedItemsPresentation
        self.launcherDefaultView = storedLauncherDefaultView
        self.filterCycleOrder = storedFilterCycleOrder
        self.lastLauncherBrowseMode = storedLastLauncherBrowseMode
        self.richPasteNoticeCountSeen = defaults.object(forKey: Keys.richPasteNoticeCountSeen) as? Int ?? 0
        self.onboardingVersion = storedOnboardingVersion
        self.onboardingCohort = storedOnboardingCohort
        // init 赋值不触发 didSet，需手动同步确保 AppleLanguages 和持久化值一致
        if let langs = storedAppLanguage.appleLanguagesValue {
            defaults.set(langs, forKey: "AppleLanguages")
        } else {
            defaults.removeObject(forKey: "AppleLanguages")
        }
        refreshLaunchAtLoginStatus()
    }

    func refreshLaunchAtLoginStatus() {
        switch LoginItemService.state {
        case .enabled:
            launchAtLoginEnabled = true
            launchAtLoginNote = nil
        case .requiresApproval:
            launchAtLoginEnabled = false
            launchAtLoginNote = NSLocalizedString(
                "Clipin is waiting for approval in System Settings. Turn it back on there to start at login.",
                comment: ""
            )
        case .disabled:
            launchAtLoginEnabled = false
            launchAtLoginNote = nil
        }
    }

    /// 迁移旧实现的登录项注册：
    /// - 早期版本用 `SMAppService.mainApp`（无法带启动参数）；
    /// - 开发中间态曾手写 `~/Library/LaunchAgents` plist（系统设置不可见）。
    /// 两者都要清掉，否则登录时会拉起不带 `--login-launch` 的重复实例。
    /// 旧用户「开启」的登录项迁移为 bundle 内 agent；用户撤销过的同意不能重新打开。
    func migrateLegacyLoginItemIfNeeded() {
        // 测试宿主是真实 App 进程，迁移会改开发者本机登录项，必须跳过。
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }

        let legacyMain = SMAppService.mainApp
        let legacyEnabled = legacyMain.status == .enabled
        let legacyRequiresApproval = legacyMain.status == .requiresApproval

        if legacyEnabled || legacyRequiresApproval {
            do {
                try legacyMain.unregister()
            } catch {
                // 旧项还在时继续注册新 agent 会造成登录时双实例，宁可本次不迁移。
                ClipinLog.settings.error(
                    "清理旧登录项失败，跳过迁移: \(error.localizedDescription, privacy: .public)"
                )
                refreshLaunchAtLoginStatus()
                return
            }
        }

        let strayPlist = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.ccfco.Clipin.login.plist")
        let hadStrayPlist = FileManager.default.fileExists(atPath: strayPlist.path)
        if hadStrayPlist {
            do {
                try FileManager.default.removeItem(at: strayPlist)
            } catch {
                ClipinLog.settings.error(
                    "删除旧登录项 plist 失败，跳过迁移: \(error.localizedDescription, privacy: .public)"
                )
                refreshLaunchAtLoginStatus()
                return
            }
        }

        switch LoginItemMigration.action(
            legacyEnabled: legacyEnabled,
            legacyRequiresApproval: legacyRequiresApproval,
            hadStrayPlist: hadStrayPlist
        ) {
        case .none, .cleanupOnly:
            break
        case .enableAgent:
            // 开发中间态手写的 plist 会在 BTM 留下「legacy agent」记录，
            // 使 agent status 误报 enabled 但登录时找不到 plist。先清再注册。
            try? LoginItemService.setEnabled(false)
            do {
                try LoginItemService.setEnabled(true)
            } catch {
                ClipinLog.settings.error(
                    "迁移登录项失败: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        refreshLaunchAtLoginStatus()
    }

    func resolvedLaunchBrowseMode() -> LauncherBrowseMode {
        switch launcherDefaultView {
        case .allItems:
            return .all
        case .pinnedItems:
            return .pinned
        case .rememberLastView:
            return lastLauncherBrowseMode
        }
    }

    func recordLastLauncherBrowseMode(_ mode: LauncherBrowseMode) {
        lastLauncherBrowseMode = mode
    }

    func moveFilter(_ mode: LauncherBrowseMode, by offset: Int) {
        guard let index = filterCycleOrder.firstIndex(of: mode) else { return }
        let target = index + offset
        guard filterCycleOrder.indices.contains(target) else { return }
        filterCycleOrder.swapAt(index, target)
    }

    func resetFilterCycleOrder() {
        filterCycleOrder = LauncherBrowseMode.defaultFilterCycleOrder
    }

    func reportShortcutRegistrationFailure(
        requested: HotKeyShortcut,
        restored: HotKeyShortcut,
        status: Int32
    ) {
        shortcutRegistrationNote = String(
            format: NSLocalizedString("Shortcut %@ could not be registered, so %@ is still active. macOS status: %d.", comment: ""),
            requested.displayString,
            restored.displayString,
            status
        )
    }

    func clearShortcutRegistrationNote() {
        shortcutRegistrationNote = nil
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItemService.setEnabled(enabled)
            refreshLaunchAtLoginStatus()
        } catch {
            refreshLaunchAtLoginStatus()
            launchAtLoginNote = error.localizedDescription
        }
    }

    var hasCompletedOnboarding: Bool {
        onboardingVersion >= Self.currentOnboardingVersion
    }

    /// 只对真正的新安装展示首次引导。
    /// 现有用户会在第一次判定时被归类为 legacy install 并直接视为已完成；
    /// 真正的新安装会被归类为 new install，在完成 onboarding 前始终继续展示。
    func shouldShowOnboarding(
        core: ClipinCore,
        permissionGranted: Bool,
        hadExistingStorageBeforeBootstrap: Bool
    ) -> Bool {
        guard !hasCompletedOnboarding else { return false }

        switch resolveOnboardingCohort(
            core: core,
            permissionGranted: permissionGranted,
            hadExistingStorageBeforeBootstrap: hadExistingStorageBeforeBootstrap
        ) {
        case .legacyInstall:
            markOnboardingCompleted()
            return false
        case .newInstall:
            return true
        }
    }

    func markOnboardingCompleted() {
        let nextVersion = Self.currentOnboardingVersion
        guard onboardingVersion != nextVersion else { return }
        onboardingVersion = nextVersion
        defaults.set(nextVersion, forKey: Keys.onboardingVersion)
    }

    /// 调试辅助：把 onboarding 还原为“未完成”，方便重复验证首次启动路径。
    func resetOnboardingForTesting() {
        onboardingVersion = 0
        onboardingCohort = nil
        defaults.removeObject(forKey: Keys.onboardingVersion)
        defaults.removeObject(forKey: Keys.onboardingCohort)
    }

    private func resolveOnboardingCohort(
        core: ClipinCore,
        permissionGranted: Bool,
        hadExistingStorageBeforeBootstrap: Bool
    ) -> OnboardingCohort {
        if let onboardingCohort {
            return onboardingCohort
        }

        let cohort: OnboardingCohort = looksLikeLegacyInstall(
            core: core,
            permissionGranted: permissionGranted,
            hadExistingStorageBeforeBootstrap: hadExistingStorageBeforeBootstrap
        ) ? .legacyInstall : .newInstall

        onboardingCohort = cohort
        defaults.set(cohort.rawValue, forKey: Keys.onboardingCohort)
        return cohort
    }

    private func looksLikeLegacyInstall(
        core: ClipinCore,
        permissionGranted: Bool,
        hadExistingStorageBeforeBootstrap: Bool
    ) -> Bool {
        if hadExistingStorageBeforeBootstrap {
            return true
        }

        if permissionGranted {
            return true
        }

        // getListItems 现在 throws；这里是引导流程的"是否已经有历史"探测，
        // 失败时按"探测不到 = 假设无历史"处理是合理的：onboarding 入口宁可多走一次，
        // 也不要因 DB 偶发错误把用户锁在 onboarding 外。但失败必须 log，不能裸 try?。
        do {
            if try !core.getListItems(limit: 1, offset: 0, typeFilter: nil).isEmpty {
                return true
            }
        } catch {
            ClipinLog.settings.error("existing-history probe failed during onboarding decision: \(error.localizedDescription, privacy: .public)")
        }

        return Self.legacyInstallKeys.contains { defaults.object(forKey: $0) != nil }
    }
}

enum AutoBackupInterval: String, CaseIterable {
    case hourly = "hourly"
    case daily  = "daily"
    case weekly = "weekly"
    // 历史：v1 有 .monthly（迁 .weekly），v2/v3 有 .onChange（迁 .daily）。
    // 现在统一为三档周期定时备份——无事件触发型，去掉了 onChange 的两层节流胶水。

    var displayName: String {
        switch self {
        case .hourly: return NSLocalizedString("Hourly", comment: "")
        case .daily:  return NSLocalizedString("Daily", comment: "")
        case .weekly: return NSLocalizedString("Weekly", comment: "")
        }
    }

    /// 两次备份之间的最小间隔
    var backupInterval: TimeInterval {
        switch self {
        case .hourly: return 60 * 60
        case .daily:  return 24 * 60 * 60
        case .weekly: return 7 * 24 * 60 * 60
        }
    }

    /// 定时检查"是否逾期"的轮询间隔，远小于 backupInterval 以保证不漏触发
    var checkInterval: TimeInterval {
        switch self {
        case .hourly: return 5 * 60             // 每 5 分钟检查
        case .daily:  return 60 * 60            // 每小时检查
        case .weekly: return 6 * 60 * 60        // 每 6 小时检查
        }
    }
}
