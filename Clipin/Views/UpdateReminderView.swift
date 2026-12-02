import SwiftUI

struct UpdateReminderView: View {
    /// 浮层宽度的单一真相源：窗口 frame 与视图 `.frame(width:)` 共用，
    /// 避免两处写死 360 漂移导致 fittingSize 高度算错。
    static let preferredWidth: CGFloat = 360

    @ObservedObject var reminder: UpdateReminderService
    let release: ReleaseInfo
    let onLater: () -> Void
    let onViewRelease: () -> Void
    let onDownload: () -> Void

    private var titleText: LocalizedStringKey {
        switch reminder.installState {
        case .readyToInstall: return "Update ready to install"
        case .downloading:    return "Downloading update"
        case .idle:           return "New update available"
        }
    }

    private var subtitleText: String {
        switch reminder.installState {
        case .readyToInstall:
            return String(
                format: NSLocalizedString("Clipin %@ is ready. Restart to finish installing.", comment: ""),
                reminder.readyVersion ?? release.displayVersion
            )
        case .downloading:
            return String(
                format: NSLocalizedString("Clipin %@ is downloading in the background.", comment: ""),
                release.displayVersion
            )
        case .idle:
            return String(
                format: NSLocalizedString("Clipin %@ is ready to install.", comment: ""),
                release.displayVersion
            )
        }
    }

    private var symbolName: String {
        switch reminder.installState {
        case .readyToInstall: return "arrow.triangle.2.circlepath.circle.fill"
        case .downloading:    return "arrow.down.circle.fill"
        case .idle:           return "arrow.down.circle.fill"
        }
    }

    var body: some View {
        ZStack {
            Color.clear
                .clipinChromeGlass(cornerRadius: ClipinChrome.cornerShell)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: ClipinChrome.groupGap) {
                HStack(alignment: .top, spacing: ClipinChrome.groupGap) {
                    ClipinSymbolOrb(
                        systemImage: symbolName,
                        size: 48,
                        iconSize: 18
                    )

                    VStack(alignment: .leading, spacing: ClipinChrome.gap) {
                        Text(titleText)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.primary)

                        Text(subtitleText)
                            .font(.system(size: 12))
                            .foregroundStyle(ClipinInk.secondary)
                    }

                    Spacer(minLength: 0)
                }

                if !release.notesPreview.isEmpty {
                    Text(release.notesPreview)
                        .font(.system(size: 11))
                        .foregroundStyle(ClipinInk.secondary)
                        .lineLimit(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(ClipinChrome.groupGap)
                        .background(
                            ClipinContentSurface(cornerRadius: ClipinChrome.cornerSurface)
                        )
                }

                HStack(spacing: ClipinChrome.gap) {
                    Button("Later", action: onLater)
                        .buttonStyle(.glass)

                    Button("View Release", action: onViewRelease)
                        .buttonStyle(.glass)

                    Spacer(minLength: 0)

                    switch reminder.installState {
                    case .readyToInstall:
                        Button("Restart to Update", action: onDownload)
                            .buttonStyle(.glassProminent)
                    case .downloading:
                        HStack(spacing: ClipinChrome.gap) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Downloading…")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(ClipinInk.secondary)
                        }
                    case .idle:
                        Button("Install Update", action: onDownload)
                            .buttonStyle(.glassProminent)
                    }
                }
            }
            .padding(ClipinChrome.groupGap)
        }
        .frame(width: Self.preferredWidth)
    }
}
