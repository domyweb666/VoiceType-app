import SwiftUI

/// 錄音大鈕中間那支麥克風（2026-12-10 米：「模擬成真實麥克風也許有點意思」）。
/// 畫成直立的錄音室麥克風：銀色網罩頭（一格一格的網孔、中間一圈金屬環）、U 形支架、短柄和底座。
/// 只管長相，不收點擊；尺寸全在 `Token.Shape.mic*`。
struct MicrophoneGlyph: View {
    private var yokeWidth: CGFloat {
        Token.Shape.micHeadWidth + Token.Shape.micYokeGap * 2
    }

    /// 支架那個圓的頂端：圓心對準網罩下半圓的圓心，下半圈離網罩底留 `micYokeGap`。
    private var yokeTop: CGFloat {
        Token.Shape.micHeadHeight - Token.Shape.micHeadWidth / 2 - yokeWidth / 2
    }

    var body: some View {
        VStack(spacing: .zero) {
            ZStack(alignment: .top) {
                head
                yoke
                    .offset(y: yokeTop)
            }
            .frame(
                height: Token.Shape.micHeadHeight + Token.Shape.micYokeGap + Token.Shape
                    .micStandLine,
                alignment: .top
            )
            Rectangle()
                .fill(Token.Colors.actionInk)
                .frame(width: Token.Shape.micStandLine, height: Token.Shape.micStemHeight)
            Capsule()
                .fill(Token.Colors.actionInk)
                .frame(width: Token.Shape.micBaseWidth, height: Token.Shape.micStandLine)
        }
        .accessibilityHidden(true)
    }

    /// 網罩頭：銀色漸層的膠囊，蓋上一層網孔，中間一圈金屬環。
    private var head: some View {
        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        Token.Colors.textSecondary,
                        Token.Colors.textPrimary,
                        Token.Colors.textTertiary,
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay {
                Canvas { context, size in
                    Self.drawGrille(in: &context, size: size)
                }
                .clipShape(Capsule())
            }
            .overlay {
                Rectangle()
                    .fill(Token.Colors.textTertiary)
                    .frame(height: Token.Shape.micBand)
            }
            .overlay {
                Capsule()
                    .strokeBorder(Token.Colors.textTertiary, lineWidth: Token.Shape.hairline)
            }
            .frame(width: Token.Shape.micHeadWidth, height: Token.Shape.micHeadHeight)
    }

    /// U 形支架：一個圓只畫下半圈，兩端托住網罩兩側。
    private var yoke: some View {
        Circle()
            .trim(from: 0, to: 0.5)
            .stroke(
                Token.Colors.actionInk,
                style: StrokeStyle(lineWidth: Token.Shape.micStandLine, lineCap: .round)
            )
            .frame(width: yokeWidth, height: yokeWidth)
    }

    /// 網孔：錯開排的小圓點，像真的麥克風網罩。
    private static func drawGrille(in context: inout GraphicsContext, size: CGSize) {
        let step = Token.Shape.micGrilleStep
        let dot = Token.Shape.micGrilleDot
        var row = 0
        var y = step / 2
        while y < size.height {
            var x = row.isMultiple(of: 2) ? step / 2 : step
            while x < size.width {
                let rect = CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot)
                context.fill(Path(ellipseIn: rect), with: .color(Token.Colors.groupedBackground))
                x += step
            }
            y += step
            row += 1
        }
    }
}
