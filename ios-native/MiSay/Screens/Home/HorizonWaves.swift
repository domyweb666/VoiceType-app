import SwiftUI

/// 圓外三圈細弧（2026-12-27 米：「用 E 地平線」）。待機是靜止的弧；錄音中照音量往外散、起伏、往旁邊流。
/// 音量的算法、省電的做法跟 `RecordingWaveform` 同一套：只有錄音中才照時間軸重畫，停了就不畫。
/// 減少動態時弧線不流動，改成最裡面那圈上一段從中間往兩邊伸縮的粗弧，看得出有在收音。
struct HorizonWaves: View {
    let metrics: HorizonMetrics
    let recorder: Recorder
    let isListening: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var easing = WaveEasing()

    var body: some View {
        let isFlowing = isListening && recorder.isRecording && !recorder.isPaused
        if reduceMotion {
            ZStack {
                Canvas { context, _ in
                    draw(loudness: .zero, seconds: .zero, in: &context)
                }
                if isFlowing {
                    HorizonLevelArc(metrics: metrics, recorder: recorder)
                }
            }
        } else {
            flowingRings(isFlowing: isFlowing)
        }
    }

    private func flowingRings(isFlowing: Bool) -> some View {
        let schedule = AnimationTimelineSchedule(
            minimumInterval: 1 / Token.Waveform.framesPerSecond,
            paused: !isFlowing
        )
        return TimelineView(schedule) { timeline in
            let moment = timeline.date
            Canvas { context, _ in
                guard isFlowing else {
                    draw(loudness: .zero, seconds: .zero, in: &context)
                    return
                }
                // 音量在畫的時候才讀：這裡讀不會被記成依賴，一秒只照時間軸畫那幾次。
                let target = WaveEasing.loudness(of: recorder.levels)
                let eased = easing.value(toward: target, at: moment)
                draw(
                    loudness: max(Token.Waveform.restAmplitude, eased),
                    seconds: moment.timeIntervalSinceReferenceDate,
                    in: &context
                )
            }
        }
    }

    private func draw(loudness: Double, seconds: Double, in context: inout GraphicsContext) {
        for ring in Token.Horizon.rings {
            let points = metrics.ringPoints(ring, loudness: loudness, seconds: seconds)
            let opacity = isListening ? ring.opacity : ring.restOpacity
            context.stroke(
                Path { $0.addLines(points) },
                with: .color(Token.Horizon.ring.opacity(opacity)),
                style: StrokeStyle(lineWidth: ring.lineWidth, lineCap: .round)
            )
        }
    }
}

/// 減少動態時的音量。自己一個畫面：音量一秒來 20 次，只重畫這一段。
private struct HorizonLevelArc: View {
    let metrics: HorizonMetrics
    let recorder: Recorder

    var body: some View {
        let loudness = WaveEasing.loudness(of: recorder.levels)
        let half = Token.Horizon.ringSpan * max(Token.Horizon.levelMinShare, loudness)
        Path { path in
            guard let ring = Token.Horizon.rings.last else {
                return
            }
            path.addArc(
                center: CGPoint(
                    x: metrics.size.width / 2,
                    y: metrics.lowTop + metrics.lowRadius
                ),
                radius: metrics.ringRadius(ring),
                startAngle: .radians(-Double.pi / 2 - half),
                endAngle: .radians(-Double.pi / 2 + half),
                clockwise: false
            )
        }
        .stroke(
            Token.Horizon.ring,
            style: StrokeStyle(lineWidth: Token.Horizon.levelLineWidth, lineCap: .round)
        )
    }
}
