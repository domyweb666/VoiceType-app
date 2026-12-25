import SwiftUI

/// 每一列右邊那顆：「Plus」「4 點」。讀屏跟著那一列的名稱一起唸（`PlusQuote.spoken`），這顆自己不唸。
struct PlusQuoteBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Token.Fonts.secondary.weight(.semibold))
            .foregroundStyle(Token.Colors.textPrimary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Token.Space.m)
            .padding(.vertical, Token.Space.xs)
            .background(Token.Colors.accentSoft, in: Capsule())
            .accessibilityHidden(true)
    }
}

/// 清單上面那條：「標 Plus 的要訂閱才能用。／看方案」「還有 126 點。右邊是這篇要扣的點數。」
struct PlusQuoteNotice: View {
    let notice: PlusQuote.Notice
    let onPlans: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Token.Space.m) {
                message
                    .fixedSize(horizontal: notice.offersPlans, vertical: false)
                Spacer(minLength: Token.Space.s)
                plansButton
            }
            // 字放大時鈕換到下一行。
            VStack(alignment: .leading, spacing: .zero) {
                message
                plansButton
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var message: some View {
        Text(notice.message)
            .font(Token.Fonts.secondary)
            .foregroundStyle(Token.Colors.textPrimary)
    }

    @ViewBuilder
    private var plansButton: some View {
        if notice.offersPlans {
            Button(action: onPlans) {
                Text(PlusQuote.plansTitle)
                    .font(Token.Fonts.secondary.weight(.semibold))
                    .underline()
                    .foregroundStyle(Token.Colors.textPrimary)
                    .frame(minHeight: Token.Shape.minTap)
                    .contentShape(Rectangle())
            }
            // 清單的一列裡有鈕時，不寫這個整列都會變成那顆鈕。
            .buttonStyle(.borderless)
        }
    }
}
