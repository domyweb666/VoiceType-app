import SwiftUI

/// 扣款時間軸：今天、提醒那天、第一次扣款那天。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 圖示的圓從粉紅換成深紫。
struct PlusTimeline: View {
    let steps: [PaywallText.Step]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var circle = Token.Shape.actionBarIconHeight

    var body: some View {
        Grid(
            alignment: .topLeading,
            horizontalSpacing: Token.Space.m,
            verticalSpacing: .zero
        ) {
            ForEach(steps, id: \.title) { step in
                GridRow {
                    mark(step, isLast: step == steps.last)
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: Token.Space.xs) {
                            title(step)
                            detail(step)
                        }
                        .padding(.bottom, Token.Space.l)
                        .accessibilityElement(children: .combine)
                    } else {
                        title(step)
                            .padding(.top, Token.Space.xs)
                        detail(step)
                            .padding(.vertical, Token.Space.xs)
                    }
                }
            }
        }
        .foregroundStyle(Token.Colors.textPrimary)
        .padding(Token.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Token.Colors.rowBackground,
            in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
        )
    }

    /// 圓底圖示，下面一小段線接到下一步。
    private func mark(_ step: PaywallText.Step, isLast: Bool) -> some View {
        VStack(spacing: .zero) {
            Image(systemName: step.systemImage)
                .font(Token.Fonts.secondary)
                .frame(width: circle, height: circle)
                .foregroundStyle(Token.Horizon.ground)
                .background(Token.Horizon.line, in: Circle())
            if !isLast {
                Rectangle()
                    .fill(Token.Horizon.track)
                    .frame(width: PlusOutlineButtonStyle.thickLine)
                    .frame(minHeight: Token.Space.s, maxHeight: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func title(_ step: PaywallText.Step) -> some View {
        Text(step.title)
            .font(Token.Fonts.secondary.bold())
    }

    private func detail(_ step: PaywallText.Step) -> some View {
        Text(step.detail)
            .font(Token.Fonts.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
