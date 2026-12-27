import SwiftUI

/// 錄音畫面的聲波。
/// 2026-11-27 B 版：一排細直條橫跨整寬，最新的在右邊、越舊越淡。
/// 2026-12-15 米：「中間的那個音波，有沒有比較好看的呈現方式」。四款比較稿推薦 B（對稱粗條），先做了 B；
/// 米看完說「錄音畫面選C」：三條平滑的曲線疊在一起，中間起伏、兩端收成平線，
/// 波高跟著現在的音量，線一直往旁邊流；不講時是一條平線。
/// 平滑都在這一層算，不動 `Recorder` 的取樣與存檔；數字在 `Token.Waveform`。
/// 被打斷時（`isDimmed`）停在那一刻的樣子、改成灰的。
/// 減少動態時不畫會流動的線，改成一條從中間往兩邊伸縮的音量條。
/// 要一直重畫才會流動，很耗電：只有錄音中才照時間軸一直畫（一秒最多 `Token.Waveform.framesPerSecond` 次），
/// 停了、減少動態都不重畫。
/// 2026-12-27 米：「用 E 地平線」：首頁換成圓外的細弧（`HorizonWaves`），這個只剩文字稿頁「接著錄」的半頁面板在用。
struct RecordingWaveform: View {
    let recorder: Recorder
    var isDimmed = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 波高往現在的音量靠到哪了。畫的時候才更新（見 `WaveEasing`）
    @State private var easing = WaveEasing()
    /// 不流動時線停在這一刻的樣子。線怎麼彎是照時鐘算的，被打斷時換上來的灰線會停在剛才流到的地方
    @State private var appearedAt = Date.now

    var body: some View {
        let color = isDimmed ? Token.Colors.textTertiary : Token.Colors.waveform
        Group {
            if reduceMotion {
                // 減少動態沒有時間軸：音量要在 body 裡讀，聲音來了才會重畫。
                levelBar(WaveEasing.loudness(of: recorder.levels), color: color)
            } else {
                waveLines(color: color)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Token.Shape.primaryTap)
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

    /// 三條線。錄音中照時間軸一直流；停了時間軸暫停，不重畫。
    private func waveLines(color: Color) -> some View {
        let isFlowing = recorder.isRecording && !isDimmed
        let schedule = AnimationTimelineSchedule(
            minimumInterval: 1 / Token.Waveform.framesPerSecond,
            paused: !isFlowing
        )
        return TimelineView(schedule) { timeline in
            // 停著時不用時間軸給的時間：就算被叫去重畫，線也停在同一個樣子。
            let moment = isFlowing ? timeline.date : appearedAt
            Canvas { context, size in
                // 音量在畫的時候才讀：這裡讀不會被記成依賴，聲音來了不會多畫一次，一秒只照時間軸畫。
                let loudness = WaveEasing.loudness(of: recorder.levels)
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
}
