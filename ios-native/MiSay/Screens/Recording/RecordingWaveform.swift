import SwiftUI

/// 錄音畫面的聲波。
/// 2026-11-27 B 版：一排細直條橫跨整寬，最新的在右邊、越舊越淡。
/// 2026-12-15 米：「中間的那個音波，有沒有比較好看的呈現方式」：舊的看起來稀疏、長短亂跳、左半褪色、
/// 不講時像一條虛線。四款比較稿選 B「中間往兩邊的對稱粗條」：31 根寬 6 的圓條，中間高兩邊低，
/// 整排跟著現在的音量一起長高變矮（衝上去快、退下來慢），條跟條的高低取最近一兩秒的音量當紋路；
/// 不講時縮成中間一小撮矮條。原地長高變矮、不往旁邊捲，音量一秒只來 20 次也看起來順。
/// 平滑都在這一層算，不動 `Recorder` 的取樣與存檔；數字在 `Token.Waveform`。
/// 首頁待機沒在錄（`recorder` 是 nil）是那一小撮灰的；被打斷時（`isDimmed`）留著剛才的形狀、改成灰的。
/// 減少動態時不畫會長高變矮的條，改成一條從中間往兩邊伸縮的音量條。
/// 整排用一個 `Canvas` 畫，不是 31 個 view：一秒重畫 20 次，錄一小時也不吃力。
struct RecordingWaveform: View {
    let recorder: Recorder?
    var height = Token.Shape.stageWaveHeight
    var isDimmed = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 音量要在 body 裡讀：Canvas 的畫圖閉包不在 body 裡跑，在裡面讀不會被記成依賴，聲音來了也不會重畫。
        let levels = recorder?.levels ?? []
        let color = isDimmed || recorder == nil ? Token.Colors.textTertiary : Token.Colors.waveform
        Group {
            if reduceMotion {
                levelBar(Self.loudness(of: levels.map(Self.displayLevel)), color: color)
            } else {
                Canvas { context, size in
                    Self.drawBars(levels: levels, color: color, in: &context, size: size)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityHidden(true)
    }

    /// 減少動態：一條從中間往兩邊伸縮的音量條，不畫會長高變矮的條。
    private func levelBar(_ loudness: Double, color: Color) -> some View {
        GeometryReader { geometry in
            Capsule()
                .fill(color)
                .frame(
                    width: max(Token.Shape.waveBarWidth, geometry.size.width * loudness),
                    height: Token.Space.s
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private static func drawBars(
        levels: [Double],
        color: Color,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let heights = barHeights(levels: levels, height: size.height)
        let barWidth = Token.Shape.waveBarWidth
        let pitch = size.width / CGFloat(heights.count)
        for (index, barHeight) in heights.enumerated() where barHeight > 0 {
            // 比條寬還矮的畫成圓點，再用濃淡讓它慢慢浮出來。
            let drawnHeight = max(barHeight, barWidth)
            let rect = CGRect(
                x: pitch * (CGFloat(index) + 0.5) - barWidth / 2,
                y: (size.height - drawnHeight) / 2,
                width: barWidth,
                height: drawnHeight
            )
            let opacity = min(1, barHeight / Token.Waveform.fadeHeight)
            context.fill(
                Path(roundedRect: rect, cornerRadius: barWidth / 2),
                with: .color(color.opacity(opacity))
            )
        }
    }

    /// 每根條的高，中間那根在正中間。沒有音量（首頁待機）就只剩不講時那一小撮。
    private static func barHeights(levels: [Double], height: CGFloat) -> [CGFloat] {
        let wave = Token.Waveform.self
        let shown = levels.map(displayLevel)
        let currentLoudness = loudness(of: shown)
        let center = (wave.barCount - 1) / 2
        let texturePeak = recentPeak(of: shown, center: center)
        return (0 ..< wave.barCount).map { index in
            let distance = abs(index - center)
            let share = Double(distance) / Double(center)
            let bell = pow(cos(share * .pi / 2), 2)
            let reach = wave.edgeReach + (1 - wave.edgeReach) * bell
            let offset = Int((Double(distance) * wave.historyStep).rounded())
            let texture = min(1, smoothed(shown, at: shown.count - 1 - offset) / texturePeak)
            let level = currentLoudness * (wave.textureFloor + (1 - wave.textureFloor) * texture)
            let rest = restHeight(at: share)
            return rest + (height - rest) * CGFloat(level * reach)
        }
    }

    /// 小於底噪當沒聲音，再開次方：講話大多落在 0.1～0.5，直接畫太矮。
    private static func displayLevel(_ level: Double) -> Double {
        let gate = Token.Waveform.noiseGate
        let aboveNoise = max(0, (level - gate) / (1 - gate))
        return pow(aboveNoise, Token.Waveform.loudnessCurve)
    }

    /// 現在的音量：衝上去馬上到，退下來每一格乘一次 `release`。
    private static func loudness(of shown: [Double]) -> Double {
        var loudness = 0.0
        var weight = 1.0
        for value in shown.reversed() {
            loudness = max(loudness, value * weight)
            weight *= Token.Waveform.release
        }
        return loudness
    }

    /// 紋路會取到的那一段裡最大聲的，拿來把紋路拉到 0～1。
    private static func recentPeak(of shown: [Double], center: Int) -> Double {
        let reach = Int((Double(center) * Token.Waveform.historyStep).rounded()) + 2
        return max(Token.Waveform.texturePeakFloor, shown.suffix(reach).max() ?? 0)
    }

    /// 左右各一格平均（中間那格算兩次），條才不會一格一格亂跳。超出範圍當沒聲音。
    private static func smoothed(_ shown: [Double], at index: Int) -> Double {
        guard shown.indices.contains(index) else {
            return 0
        }
        let before = shown[max(index - 1, 0)]
        let after = shown[min(index + 1, shown.count - 1)]
        return (before + 2 * shown[index] + after) / 4
    }

    /// 不講時中間那一小撮：中間最高，到 `restSpan` 那裡降到 0。
    private static func restHeight(at share: Double) -> CGFloat {
        let ratio = share / Token.Waveform.restSpan
        guard ratio < 1 else {
            return 0
        }
        return Token.Waveform.restPeak * CGFloat(1 - ratio * ratio)
    }
}
