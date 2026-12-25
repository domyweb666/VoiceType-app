import SwiftUI

/// 次要的膠囊鈕（2026-12-25 錄完先挑）：跟主要按鈕並排時用，看得出能按、又不搶主要那顆。
/// 預設白底深字；清單卡片裡的「不要」「整理」換底色與字色。
struct SurfaceButtonStyle: ButtonStyle {
    var ink = Token.Colors.textPrimary
    var fill = Token.Colors.rowBackground
    var minHeight = Token.Shape.primaryTap

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Token.Fonts.rowTitle)
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
            .opacity(
                Token.Motion.buttonOpacity(
                    isEnabled: isEnabled,
                    isPressed: configuration.isPressed
                )
            )
    }
}
