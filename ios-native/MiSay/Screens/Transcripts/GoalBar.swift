import SwiftUI

/// 字數目標那一行（2026-12-20 米：「開工」，依 12/20 交接）：「3,180／5,000 字」，到了在右邊打一個小勾。
/// 不寫百分之幾、不說完成；點了改目標，跟「⋯」裡是同一份選單。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：從標題下面搬到弧線下方正中，
/// 打字時換到頂上中間；原本的細條拿掉，走到哪看弧線。芋頭貼紙太幼稚，換成深紫的勾。
struct GoalBar<Options: View>: View {
    let text: String
    let menuTitle: String
    let isStamped: Bool
    /// 打字跨過目標一次加一，勾就跳一次。打開時本來就到了的只是放著。
    let stampCount: Int
    @ViewBuilder let options: () -> Options

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var stampSize = Token.Manuscript.stampSize

    var body: some View {
        Menu {
            options()
        } label: {
            Text(text)
                .font(Token.Fonts.footnote.weight(.semibold))
                .foregroundStyle(Token.Horizon.line)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.trailing, isStamped ? stampSize + Token.Space.xs : .zero)
                .frame(minWidth: Token.Shape.minTap, minHeight: Token.Shape.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(text + (isStamped ? "，到目標了，" : "，") + menuTitle)
        .overlay(alignment: .trailing) {
            // 還沒到時也先放著、只是看不見：跨過那一下它已經在畫面上，才跳得出來。
            GoalStamp(size: stampSize, plays: reduceMotion ? 0 : stampCount)
                .opacity(isStamped ? 1 : 0)
        }
    }
}

/// 到目標的小勾。
private struct GoalStamp: View {
    let size: CGFloat
    /// 這個數字變了就跳一次；0 是不跳，直接放著。
    let plays: Int

    /// 跳出來途中的樣子。
    private struct Pose {
        var scale: CGFloat = 1
        var opacity: Double = 1
    }

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(Token.Horizon.line)
            .frame(width: size, height: size)
            .keyframeAnimator(initialValue: Pose(), trigger: plays) { image, pose in
                image
                    .scaleEffect(pose.scale)
                    .opacity(pose.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    MoveKeyframe(Token.Manuscript.stampFromScale)
                    SpringKeyframe(1, duration: Token.Manuscript.stampSeconds, spring: Self.spring)
                }
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(0)
                    LinearKeyframe(1, duration: Token.Manuscript.stampFadeInSeconds)
                }
            }
            // 只是裝飾，點到它要穿過去按到後面那行。
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private static let spring = Spring(
        duration: Token.Manuscript.stampSeconds,
        bounce: Token.Manuscript.stampBounce
    )
}
