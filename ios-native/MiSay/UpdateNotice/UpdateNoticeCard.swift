import Accessibility
import SwiftUI

/// 「有新版本」那張卡。不蓋住畫面、不用先處理：底下的鈕照樣按得到。
struct UpdateNoticeCard: View {
    let appName: String
    let version: String
    let style: UpdateNoticeStyle
    let onOpenStore: () -> Void
    let onDismiss: () -> Void

    private static let title = "有新版本"

    private var message: String {
        "\(appName) \(version) 可以更新了"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: style.metrics.gap) {
            HStack(alignment: .top, spacing: style.metrics.gap) {
                VStack(alignment: .leading, spacing: style.metrics.tight) {
                    Text(Self.title)
                        .font(style.fonts.title)
                        .foregroundStyle(style.colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(style.fonts.message)
                        .foregroundStyle(style.colors.textSecondary)
                }
                Spacer(minLength: style.metrics.tight)
                closeButton
            }
            // 字放大排不下一行就上下疊。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: style.metrics.padding) { buttons }
                VStack(alignment: .leading, spacing: style.metrics.tight) { buttons }
            }
        }
        .padding(style.metrics.padding)
        .background(
            style.colors.surface,
            in: RoundedRectangle(cornerRadius: style.metrics.cardRadius, style: .continuous)
        )
        // 卡片太高會把底下的頁擠到沒地方，最大那幾級字停在這裡。
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .onAppear {
            AccessibilityNotification.Announcement(Self.title + "，" + message).post()
        }
    }

    @ViewBuilder
    private var buttons: some View {
        UpdateNoticePrimaryButton(title: "前往 App Store", style: style, action: onOpenStore)
        Button(action: onDismiss) {
            Text("之後再說")
                .font(style.fonts.title)
                .foregroundStyle(style.colors.link)
                .frame(minHeight: style.metrics.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var closeButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(style.fonts.message)
                .foregroundStyle(style.colors.link)
                .frame(minWidth: style.metrics.minTap, minHeight: style.metrics.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("關閉更新提示")
    }
}
