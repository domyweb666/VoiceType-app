import SwiftUI

/// 更新後第一次打開的「新功能」頁。往下滑或按「知道了」收掉。
struct WhatsNewView: View {
    let appName: String
    let whatsNew: WhatsNew
    let style: UpdateNoticeStyle
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: style.metrics.padding) {
                VStack(alignment: .leading, spacing: style.metrics.tight) {
                    Text("新功能")
                        .font(style.fonts.pageTitle)
                        .foregroundStyle(style.colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(appName) \(whatsNew.version)")
                        .font(style.fonts.message)
                        .foregroundStyle(style.colors.textSecondary)
                }
                ForEach(Array(whatsNew.items.enumerated()), id: \.offset) { _, item in
                    row(item)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, style.metrics.screenMargin)
            .padding(.vertical, style.metrics.screenMargin + style.metrics.padding)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            UpdateNoticePrimaryButton(
                title: "知道了",
                style: style,
                fillsWidth: true,
                action: onClose
            )
            .padding(.horizontal, style.metrics.screenMargin)
            .padding(.vertical, style.metrics.gap)
            .background(style.colors.canvas)
        }
        .background(style.colors.canvas)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(style.metrics.sheetRadius)
    }

    private func row(_ item: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: style.metrics.gap) {
            Image(systemName: "checkmark")
                .font(style.fonts.message)
                .foregroundStyle(style.colors.accent)
                .accessibilityHidden(true)
            Text(item)
                .font(style.fonts.body)
                .foregroundStyle(style.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
