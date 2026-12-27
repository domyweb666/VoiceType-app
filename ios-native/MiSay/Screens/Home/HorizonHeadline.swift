import SwiftUI

/// 天空裡的置中大字與下面一句說明：待機「按一下開始講」、整理中「整理中…」（2026-12-27 米：「用 E 地平線」）。
struct HorizonHeadline: View {
    let title: String
    let detail: String

    @ScaledMetric(relativeTo: .largeTitle) private var size = Token.Horizon.headlineSize

    var body: some View {
        VStack(spacing: Token.Space.m) {
            Text(title)
                .font(Token.Horizon.headline(size))
                .foregroundStyle(Token.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(Token.Fonts.body)
                .foregroundStyle(Token.Colors.textSecondary)
        }
        .multilineTextAlignment(.center)
    }
}
