import SwiftUI

/// 錄音畫面的聲波。
/// 2026-11-27 B 版：一排細直條橫跨整寬，最新的在右邊、越舊越淡。
/// 2026-12-15 米：「中間的那個音波，有沒有比較好看的呈現方式」。四款比較稿推薦 B（對稱粗條），先做了 B；
/// 米看完說「錄音畫面選C」：三條平滑的曲線疊在一起，中間起伏、兩端收成平線，
/// 波高跟著現在的音量，線一直往旁邊流；不講時是一條平線。
/// 平滑都在這一層算，不動 `Recorder` 的取樣與存檔；數字在 `Token.Waveform`。
/// 首頁待機沒在錄（`recorder` 是 nil）是一條灰的平線；被打斷時（`isDimmed`）停在那一刻的樣子、改成灰的。
/// 減少動態時不畫會流動的線，改成一條從中間往兩邊伸縮的音量條。
/// 要一直重畫才會流動，很耗電：只有錄音中才照時間軸一直畫（一秒最多 `Token.Waveform.framesPerSecond` 次），
/// 停了、待機、減少動態都不重畫。
struct RecordingWaveform: View {
    let recorder: Recorder?
    var height = Token.Shape.stageWaveHeight
    var isDimmed = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 波高往現在的音量靠到哪了。畫的時候才更新（見 `WaveEasing`）
    @State private var easing = WaveEasing()
    /// 不流動時線停在這一刻的樣子。線怎麼彎是照時鐘算的，被打斷時換上來的灰線會停在剛才流到的地方
    @State private var appearedAt = Date.now

    var body: some View {
        let color = isDimmed || recorder == nil ? Token.Colors.textTertiary : Token.Colors.waveform
        Group {
            if reduceMotion {
                // 減少動態沒有時間軸：音量要在 body 裡讀，聲音來了才會重畫。
                levelBar(Self.loudness(of: recorder?.levels ?? []), color: color)
            } else {
                waveLines(color: color)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityHidden(true)
    }

    /// 減少動態：一條從中間往兩邊伸縮的音量條，不畫會流動的線。沒聲音時縮成一個圓點。
    private func levelBar(_ loudness: Double, color: Color) -> some View {
        GeometryReader { geometry in
            Capsule()
                .fill(color)
                .frame(
                    width: max(Token.Space.s, geometry.size.width * loudness),
                    height: Token.Space.s
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// 三條線。錄音中照時間軸一直流；停了、待機時時間軸暫停，不重畫。
    private func waveLines(color: Color) -> some View {
        let isFlowing = recorder?.isRecording == true && !isDimmed
        let schedule = AnimationTimelineSchedule(
            minimumInterval: 1 / Token.Waveform.framesPerSecond,
            paused: !isFlowing
        )
        return TimelineView(schedule) { timeline in
            // 停著時不用時間軸給的時間：就算被叫去重畫，線也停在同一個樣子。
            let moment = isFlowing ? timeline.date : appearedAt
            Canvas { context, size in
                // 音量在畫的時候才讀：這裡讀不會被記成依賴，聲音來了不會多畫一次，一秒只照時間軸畫。
                let loudness = Self.loudness(of: recorder?.levels ?? [])
                Self.drawCurves(
                    amplitude: isFlowing ? easing.value(toward: loudness, at: moment) : loudness,
                    moment: moment,
                    color: color,
                    in: &context,
                    size: size
                )
            }
        }
    }

    /// 由後往前畫三條線。整寬換成 -2～2 來算：兩端收成平線，中間照波高起伏，照時間往旁邊流。
    private static func drawCurves(
        amplitude: Double,
        moment: Date,
        color: Color,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        // 剛排版時寬高可能是 0，拿來除會算出畫不出來的點。
        guard size.width > 0, size.height > 0 else {
            return
        }
        let wave = Token.Waveform.self
        let room = max(0, Double(size.height / 2 - wave.edgeInset))
        let peak = max(wave.restAmplitude, amplitude) * room
        let seconds = moment.timeIntervalSinceReferenceDate
        for curve in wave.curves {
            let shift = seconds * curve.speed * wave.flowSpeedScale
            let points = stride(from: 0, through: size.width, by: wave.sampleStep).map { x in
                let position = (2 * Double(x / size.width) - 1) * wave.graphHalfWidth
                let wiggle = sin(curve.frequency * .pi * position + shift)
                let rise = peak * curve.peakShare * envelope(at: position) * wiggle
                return CGPoint(x: x, y: size.height / 2 + CGFloat(rise))
            }
            context.stroke(
                Path { $0.addLines(points) },
                with: .color(color.opacity(curve.opacity)),
                style: StrokeStyle(lineWidth: curve.lineWidth, lineCap: .round)
            )
        }
    }

    /// 中間是 1、往兩端很快掉到 0：起伏集中在中間，線的兩端收成平的（比較稿的式子）。
    private static func envelope(at position: Double) -> Double {
        let factor = Token.Waveform.envelopeFactor
        return pow(factor / (factor + pow(abs(position), factor)), factor)
    }

    /// 現在的音量（0～1）：最近幾格各自扣掉底噪、開次方，越舊的多乘幾次 `release`，取最大。
    /// 衝上去馬上到，退下來慢慢退。
    private static func loudness(of levels: [Double]) -> Double {
        var loudness = 0.0
        var weight = 1.0
        for level in levels.suffix(Token.Waveform.loudnessWindow).reversed() {
            loudness = max(loudness, displayLevel(level) * weight)
            weight *= Token.Waveform.release
        }
        return loudness
    }

    /// 小於底噪當沒聲音，再開次方：講話大多落在 0.1～0.5，直接畫太矮。
    private static func displayLevel(_ level: Double) -> Double {
        let gate = Token.Waveform.noiseGate
        let aboveNoise = max(0, (level - gate) / (1 - gate))
        return pow(aboveNoise, Token.Waveform.loudnessCurve)
    }
}

/// 波高往現在的音量靠：比較稿每 1/60 秒靠近 18%，這裡照經過的時間換算，一秒畫幾次都一樣快。
/// 音量一秒只來 20 次，中間照時間補，線才不會一頓一頓。
/// 用 class、在畫的時候才更新：改它不會叫 SwiftUI 重算畫面，一秒只照時間軸畫那幾次。
private final class WaveEasing {
    private var start = 0.0
    private var target = 0.0
    private var startedAt = Date.distantPast

    /// 音量換了，就從線現在的高度出發重新靠過去。回傳這一刻要畫多高。
    func value(toward loudness: Double, at date: Date) -> Double {
        if loudness != target {
            start = value(at: date)
            target = loudness
            startedAt = date
        }
        return value(at: date)
    }

    private func value(at date: Date) -> Double {
        let wave = Token.Waveform.self
        let frames = max(0, date.timeIntervalSince(startedAt)) * wave.easingFrameRate
        return target + (start - target) * pow(1 - wave.easingPerFrame, frames)
    }
}
