import SwiftUI

/// 首頁最底層那片地平線（2026-12-27 米：「用 E 地平線」）：細弧、淡紫大圓、粗邊、完成的勾。
/// 純裝飾：按不到、讀屏不唸，進度與狀態上面的字都有講。
struct HorizonBackdrop: View {
    let metrics: HorizonMetrics
    let scene: HorizonScene
    let recorder: Recorder

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let top = metrics.discTop(in: scene)
        let radius = metrics.discRadius(in: scene)
        let disc = HorizonDisc(top: top, radius: radius)
        ZStack {
            HorizonWaves(
                metrics: metrics,
                recorder: recorder,
                isListening: scene == .listening
            )
            .opacity(scene.hasRings ? 1 : 0)
            disc.fill(Token.Horizon.ground)
            // 還沒走到的那段只有整理中看得到，不然深紫邊的外緣會透出一圈淺的。
            disc.stroke(Token.Horizon.track, lineWidth: Token.Horizon.lineWidth)
                .opacity(scene.isWorking ? 1 : 0)
            HorizonArc(top: top, radius: radius, share: scene.lineShare)
                .stroke(
                    Token.Horizon.line,
                    style: StrokeStyle(lineWidth: Token.Horizon.lineWidth, lineCap: .round)
                )
            if scene.isDone {
                doneBadge
                    .position(x: metrics.size.width / 2, y: top)
                    .transition(.opacity)
            }
        }
        .animation(Token.Horizon.rise(reduceMotion), value: scene)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var doneBadge: some View {
        Image(systemName: "checkmark")
            .font(Token.Fonts.icon.weight(.semibold))
            .foregroundStyle(Token.Horizon.ground)
            .frame(width: Token.Horizon.badge, height: Token.Horizon.badge)
            .background(Token.Horizon.line, in: Circle())
            // 圓的大小固定，裡面的勾不跟著字放大，不然會撐出去。
            .dynamicTypeSize(.large)
    }
}
