import SwiftUI

/// 面板頂上那個圖示。讀屏不唸它，字已經講了。
/// 64 的淡紫圓底，裡面是深紫圖示（2026-12-27 跟著地平線改，原本是粉紅底紅圖示）。失敗用 `failure`（淡紅底紅圖示）。
struct IconCircle: View {
    static let failure = IconCircle(
        systemName: "exclamationmark.circle.fill",
        tint: Token.Colors.danger,
        fill: Token.Colors.dangerSoft
    )

    let systemName: String
    var tint = Token.Horizon.line
    var fill = Token.Horizon.ground

    var body: some View {
        Image(systemName: systemName)
            .font(Token.Fonts.icon)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .frame(width: Token.Shape.iconCircle, height: Token.Shape.iconCircle)
            .background(fill, in: Circle())
            .accessibilityHidden(true)
    }
}
