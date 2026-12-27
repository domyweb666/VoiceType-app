import SwiftUI

/// 付費頁的紅鈕。跟 `PrimaryButtonStyle` 只差字級：白字壓這個紅是 4.35:1，
/// 17 點半粗體不夠，20 點粗體才過（說明.md 第六節）。
struct PlusFilledButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
                .font(Token.Fonts.sectionTitle.bold())
                .foregroundStyle(Token.Colors.onAccent)
                .frame(maxWidth: .infinity, minHeight: Token.Shape.minTap)
        }
        .controlSize(.large)
        .buttonBorderShape(.capsule)
        .tint(Token.Colors.accent)
        .buttonStyle(.glassProminent)
    }
}

/// 白底黑框：還沒選方案的那顆、「管理訂閱」。紅色只留給真的會付款的。
struct PlusOutlineButtonStyle: ButtonStyle {
    /// 還沒選的那顆鈕、時間軸接到下一步的線，粗一倍。
    static let thickLine = Token.Shape.hairline * 2

    var isCompact = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(isCompact ? Token.Fonts.rowTitle : Token.Fonts.sectionTitle.bold())
            .foregroundStyle(Token.Colors.textPrimary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Token.Space.l)
            .frame(
                maxWidth: .infinity,
                minHeight: isCompact ? Token.Shape.minTap : Token.Shape.primaryTap
            )
            .background(Token.Colors.rowBackground, in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    Token.Colors.textPrimary,
                    lineWidth: isCompact ? Token.Shape.hairline : Self.thickLine
                )
            }
            .contentShape(Capsule())
            .opacity(
                Token.Motion.buttonOpacity(
                    isEnabled: isEnabled,
                    isPressed: configuration.isPressed
                )
            )
    }
}
