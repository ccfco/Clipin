import SwiftUI

/// 辅助功能权限引导页（独立窗口，非 onboarding 路径）。
/// 内容与 onboarding 权限步骤共用 `PermissionGuideView`，只负责窗口级布局。
struct PermissionView: View {
    @ObservedObject var permission: PermissionManager
    var onSkip: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Color.clear
                .clipinChromeGlass(cornerRadius: ClipinChrome.cornerShell)
                .ignoresSafeArea()

            VStack(spacing: ClipinChrome.gap) {
                PermissionGuideView(permission: permission, onSkip: onSkip)
                    .padding(ClipinChrome.groupGap)
                    .background(ClipinContentSurface(cornerRadius: ClipinChrome.cornerControl))
            }
            .padding(ClipinChrome.gap)
        }
        .frame(width: 430, height: 486)
    }
}
