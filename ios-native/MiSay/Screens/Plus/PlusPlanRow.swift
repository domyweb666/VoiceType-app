import SwiftUI

/// 一個方案，單選鈕。實際會扣的金額最大，換算和省幾成小一點（Apple 訂閱說明頁）。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 選中的換成深紫粗框、深紫勾。
struct PlusPlanRow: View {
    private static let minPriceScale: CGFloat = 0.5

    let offer: PlusOffer
    /// 「每月約 NT$249，省 36%」；沒有就不出現。
    let note: String?
    let isSelected: Bool
    let onSelect: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: onSelect) {
            layout {
                HStack(spacing: Token.Space.m) {
                    mark
                    name
                }
                Spacer(minLength: Token.Space.s)
                price
            }
            .foregroundStyle(Token.Colors.textPrimary)
            .padding(.horizontal, Token.Space.l)
            .padding(.vertical, Token.Space.m)
            .frame(maxWidth: .infinity, minHeight: Token.Shape.primaryTap, alignment: .leading)
            .background(Token.Colors.rowBackground, in: shape)
            .overlay { border }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Token.Space.s))
            : AnyLayout(HStackLayout(spacing: .zero))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
    }

    private var border: some View {
        shape.strokeBorder(
            isSelected ? Token.Horizon.line : Token.Colors.textSecondary,
            lineWidth: isSelected ? Token.Horizon.selectedLine : Token.Shape.hairline
        )
    }

    private var mark: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(Token.Fonts.icon)
            .foregroundStyle(isSelected ? Token.Horizon.line : Token.Colors.textSecondary)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: .zero) {
            Text(offer.plan.title)
                .font(Token.Fonts.rowTitle)
            if let note {
                Text(note)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private var price: some View {
        // 金額少一個字都不行：一行放不下，「／年」換到下一行；金額自己還是放不下才縮小。
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: .zero) {
                amount
                priceSuffix
            }
            VStack(alignment: .leading, spacing: .zero) {
                amount
                    .minimumScaleFactor(Self.minPriceScale)
                priceSuffix
            }
        }
        .lineLimit(1)
        .layoutPriority(1)
    }

    private var amount: some View {
        Text(offer.displayPrice)
            .font(Token.Fonts.reviewTitle)
    }

    private var priceSuffix: some View {
        Text(offer.period.priceSuffix)
            .font(Token.Fonts.footnote)
            .foregroundStyle(Token.Colors.textSecondary)
    }

    /// 斜線會被唸成「斜線」，讀屏改唸「每月」「每年」。
    private var spokenLabel: String {
        [offer.plan.title, "\(offer.period.everyWord) \(offer.displayPrice)", note]
            .compactMap(\.self)
            .joined(separator: "，")
    }
}
