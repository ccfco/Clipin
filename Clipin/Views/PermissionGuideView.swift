import SwiftUI
import PermissionFlow

/// 权限引导文案与节奏。纯函数便于单测，避免把判定散落在视图里。
enum PermissionGuideCopy {
    static func statusText(granted: Bool) -> LocalizedStringKey {
        granted ? "Granted" : "Pending"
    }

    static func primaryTitle(granted: Bool) -> LocalizedStringKey {
        granted ? "Permission Granted" : "Open System Settings"
    }

    static func staggerDelay(index: Int, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : Double(index) * 0.1
    }
}

/// 权限引导共享视图：onboarding 权限步骤与独立权限窗共用，
/// 保证两处入口的文案、节奏、拖拽行为只有一份实现。
struct PermissionGuideView: View {
    @ObservedObject var permission: PermissionManager
    var onSkip: (() -> Void)? = nil

    @State private var appeared = false
    @State private var burstToken = 0
    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ClipinChrome.groupGap) {
            header
            VStack(alignment: .leading, spacing: ClipinChrome.gap) {
                stepCard(index: 0, symbol: "gearshape", title: "Open System Settings",
                         detail: "The button below takes you straight to Accessibility.")
                stepCard(index: 1, symbol: "hand.draw", title: "Drag Clipin into the list",
                         detail: "Hold the app icon and drop it into the list, or use the + button.")
                stepCard(index: 2, symbol: "switch.2", title: "Turn the switch on",
                         detail: "Clipin appears in the list — switch it on and come back.")
            }
            permissionButton
            skipRow
        }
        .overlay {
            // 减少动态效果时不渲染撒花层，视觉直接切终态
            if !reduceMotion {
                ConfettiView(burstToken: burstToken)
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }
        }
        .onAppear {
            appeared = true
            // PermissionFlowButton 自己打开系统设置，不会经过 PermissionManager 的
            // 轮询启动；这里接管，保证授权后状态能刷新、撒花与自动重启能触发。
            permission.beginMonitoring()
        }
        .onDisappear { permission.endMonitoring() }
        .onChange(of: permission.isAccessibilityGranted) { _, granted in
            guard granted, !reduceMotion else { return }
            burstToken += 1
        }
    }

    private var header: some View {
        HStack(spacing: ClipinChrome.groupGap) {
            ClipinSymbolOrb(
                systemImage: permission.isAccessibilityGranted ? "checkmark.circle.fill" : "keyboard.badge.ellipsis",
                size: 52,
                iconSize: 20
            )

            VStack(alignment: .leading, spacing: ClipinChrome.gap) {
                Text(permission.isAccessibilityGranted
                     ? "Clipin is ready to paste back into any app."
                     : "One permission unlocks the final step.")
                    .font(.system(size: 14, weight: .semibold))
                Text(permission.isAccessibilityGranted
                     ? "Accessibility access is on."
                     : "Accessibility access lets Clipin return the selected item to the current app.")
                    .font(.system(size: 12))
                    .foregroundStyle(ClipinInk.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Text(PermissionGuideCopy.statusText(granted: permission.isAccessibilityGranted))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(permission.isAccessibilityGranted ? Color.green : ClipinInk.secondary)
                .padding(.horizontal, ClipinChrome.gap)
                .padding(.vertical, ClipinChrome.gap / 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(permission.isAccessibilityGranted ? Color.green.opacity(0.14) : ClipinHoverInk.fill)
                )
        }
    }

    private func stepCard(index: Int, symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: ClipinChrome.groupGap) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: ClipinChrome.gap / 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(ClipinInk.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : ClipinChrome.gap)
        .animation(
            reduceMotion
                ? nil
                : .easeOut(duration: 0.22)
                    .delay(PermissionGuideCopy.staggerDelay(index: index, reduceMotion: reduceMotion)),
            value: appeared
        )
    }

    @ViewBuilder
    private var permissionButton: some View {
        // 状态只用 PermissionManager 单一来源；PermissionFlow 自带的 state 只用于
        // 决定点击行为，不参与视觉。避免第三方状态与本仓状态两套真相。
        PermissionFlowButton(
            pane: .accessibility,
            suggestedAppURLs: [Bundle.main.bundleURL],
            configuration: .init(
                requiredAppURLs: [Bundle.main.bundleURL],
                localeIdentifier: SettingsStore.shared.appLanguage.appleLanguagesValue?.first
            )
        ) { _ in
            Label(
                permission.isAccessibilityGranted
                    ? String(localized: "Permission Granted")
                    : String(localized: "Open System Settings"),
                systemImage: permission.isAccessibilityGranted ? "checkmark.circle.fill" : "gearshape"
            )
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, ClipinChrome.groupGap)
            .padding(.vertical, ClipinChrome.gap)
            .background(
                RoundedRectangle(cornerRadius: ClipinChrome.cornerControl, style: .continuous)
                    .fill(permission.isAccessibilityGranted ? Color.green.opacity(0.80) : Color.accentColor)
            )
        }
        .buttonStyle(.plain)
        .disabled(permission.isAccessibilityGranted)
        .keyboardShortcut(.defaultAction)
    }

    /// 「Maybe later」出口。两处入口共用，避免独立权限窗丢失出口。
    @ViewBuilder
    private var skipRow: some View {
        if let onSkip, !permission.isAccessibilityGranted {
            Button("Maybe later") { onSkip() }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ClipinInk.tertiary)
        }
    }
}
