import SwiftUI

/// 免費版和 Plus 的比較表。讀屏一格一格唸，每格都帶欄名。
/// 字放到很大時三欄擠不下，改成一個功能一塊、免費版和 Plus 上下排。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// Plus 那欄從粉紅換成淡紫底、深紫字。
struct PlusComparisonTable: View {
    let comparison: PlusComparison

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Token.Space.s) {
            if dynamicTypeSize.isAccessibilitySize {
                stacked
            } else {
                columns
            }
            if let summary = comparison.summary {
                Text(summary)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
                    .padding(.horizontal, Token.Space.xs)
            }
        }
        .padding(Token.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Token.Colors.rowBackground,
            in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
        )
    }
}

/// 三欄。
extension PlusComparisonTable {
    private var columns: some View {
        VStack(spacing: .zero) {
            header
            ForEach(comparison.rows) { row in
                columnRow(row, isLast: row.id == comparison.rows.last?.id)
            }
        }
    }

    private var header: some View {
        HStack(spacing: .zero) {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement()
                .accessibilityLabel(PlusComparison.featureColumn)
            Text(PlusComparison.freeColumn)
                .font(Token.Fonts.rowTitle)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: .zero) {
                Text(PlusComparison.plusColumn)
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(Token.Horizon.line)
                if let note = comparison.plusNote {
                    noteText(note, isPlus: true)
                }
            }
            .accessibilityElement(children: .combine)
            .padding(.vertical, Token.Space.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Token.Horizon.ground, in: plusShape(isFirst: true, isLast: false))
        }
        .foregroundStyle(Token.Colors.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func columnRow(_ row: PlusComparison.Row, isLast: Bool) -> some View {
        HStack(spacing: .zero) {
            featureText(row)
                .padding(.horizontal, Token.Space.xs)
                .padding(.vertical, Token.Space.xs)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            cell(row.free, isPlus: false)
                .accessibilityLabel(row.spoken(row.free, column: PlusComparison.freeColumn))
            cell(row.plus, isPlus: true)
                .background(
                    Token.Horizon.ground,
                    in: plusShape(isFirst: false, isLast: isLast)
                )
                .accessibilityLabel(row.spoken(row.plus, column: PlusComparison.plusColumn))
        }
        .foregroundStyle(Token.Colors.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Token.Horizon.track)
                .frame(height: Token.Shape.hairline)
        }
    }

    private func cell(_ cell: PlusComparison.Cell, isPlus: Bool) -> some View {
        VStack(spacing: .zero) {
            Text(cell.text)
                .font(isPlus ? Token.Fonts.secondary.bold() : Token.Fonts.secondary)
            if let note = cell.note {
                noteText(note, isPlus: isPlus)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, Token.Space.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
    }

    /// Plus 那欄是一整條圓角底，每列各畫一段，頭尾才有圓角。
    private func plusShape(isFirst: Bool, isLast: Bool) -> UnevenRoundedRectangle {
        let top = isFirst ? Token.Shape.radiusField : .zero
        let bottom = isLast ? Token.Shape.radiusField : .zero
        return UnevenRoundedRectangle(
            topLeadingRadius: top,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: top,
            style: .continuous
        )
    }
}

/// 大字級的上下排，和兩種排法共用的字。
extension PlusComparisonTable {
    private var stacked: some View {
        VStack(alignment: .leading, spacing: Token.Space.l) {
            if let note = comparison.plusNote {
                stackedCell(PlusComparison.plusColumn, text: note, note: nil)
                    .accessibilityElement(children: .combine)
            }
            ForEach(comparison.rows) { row in
                VStack(alignment: .leading, spacing: Token.Space.s) {
                    featureText(row)
                    stackedCell(PlusComparison.freeColumn, text: row.free.text, note: row.free.note)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(row.spoken(row.free, column: PlusComparison.freeColumn))
                    stackedCell(
                        PlusComparison.plusColumn,
                        text: row.plus.text,
                        note: row.plus.note,
                        isPlus: true
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Token.Space.s)
                    .background(
                        Token.Horizon.ground,
                        in: RoundedRectangle(
                            cornerRadius: Token.Shape.radiusField,
                            style: .continuous
                        )
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(row.spoken(row.plus, column: PlusComparison.plusColumn))
                }
            }
        }
        .foregroundStyle(Token.Colors.textPrimary)
        .padding(Token.Space.s)
    }

    private func stackedCell(
        _ column: String,
        text: String,
        note: String?,
        isPlus: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: .zero) {
            noteText(column, isPlus: isPlus)
            Text(text)
                .font(Token.Fonts.secondary.bold())
            if let note {
                noteText(note, isPlus: isPlus)
            }
        }
    }

    private func featureText(_ row: PlusComparison.Row) -> some View {
        VStack(alignment: .leading, spacing: .zero) {
            ForEach(row.features, id: \.self) { feature in
                Text(feature)
                    .font(Token.Fonts.secondary)
            }
            if let note = row.note {
                noteText(note)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spokenHeader)
    }

    /// Plus 那欄是淡紫底，平常的灰壓上去不夠清楚，換深一點的。
    private func noteText(_ text: String, isPlus: Bool = false) -> some View {
        Text(text)
            .font(Token.Fonts.footnote)
            .foregroundStyle(
                isPlus ? Token.Horizon.groundSecondary : Token.Colors.textSecondary
            )
    }
}
