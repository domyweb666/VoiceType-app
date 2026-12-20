import SwiftUI

/// 模組自己的主要按鈕：系統的膠囊按鈕，iOS 26 是玻璃凸起樣式。
struct UpdateNoticePrimaryButton: View {
    let title: String
    let style: UpdateNoticeStyle
    var fillsWidth = false
    let action: () -> Void

    var body: some View {
        let button = Button(action: action) {
            Text(title)
                .font(style.fonts.title)
                .foregroundStyle(style.colors.onAccent)
                .frame(maxWidth: fillsWidth ? CGFloat.infinity : nil)
                .frame(minHeight: style.metrics.minTap)
        }
        .buttonBorderShape(.capsule)
        .tint(style.colors.accent)

        if #available(iOS 26, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.borderedProminent)
        }
    }
}
