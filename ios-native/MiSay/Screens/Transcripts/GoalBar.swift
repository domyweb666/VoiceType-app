import SwiftUI

/// 標題下面那一行字數目標（2026-12-20 米：「開工」，依 12/20 交接）：「3,180／5,000 字」＋慢慢填滿的細條，
/// 到了在右邊蓋一張小芋頭。不寫百分之幾、不說完成；整行點了改目標，跟「⋯」裡是同一份選單。
struct GoalBar<Options: View>: View {
    let text: String
    let menuTitle: String
    let progress: GoalProgress
    let isStamped: Bool
    /// 打字跨過目標一次加一，芋頭就「貼」一次。打開時本來就到了的只是放著。
    let stampCount: Int
    @ViewBuilder let options: () -> Options

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var stampSize = Token.Manuscript.stampSize

    var body: some View {
        Menu {
            options()
        } label: {
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                Text(text)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.link)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.trailing, isStamped ? stampSize : .zero)
                track
            }
            .frame(maxWidth: .infinity, minHeight: Token.Shape.minTap, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(text + (isStamped ? "，到目標了，" : "，") + menuTitle)
        .overlay(alignment: .trailing) {
            if isStamped {
                GoalStamp(size: stampSize, plays: reduceMotion ? 0 : stampCount)
            }
        }
        .padding(.horizontal, Token.Space.screen)
    }

    private var track: some View {
        Capsule()
            .fill(Token.Colors.sunkenBackground)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(Token.Colors.link)
                        .frame(width: proxy.size.width * progress.fraction)
                }
            }
            .frame(height: Token.Manuscript.goalTrackHeight)
            .animation(Token.Manuscript.goalFill(reduceMotion), value: progress.fraction)
    }
}

/// 到目標的小芋頭：用現成那張掛獎牌的貼紙，縮小了還認得出是「蓋章」。
private struct GoalStamp: View {
    private static let imageName = "Stickers/recordings-100"

    let size: CGFloat
    /// 這個數字變了就貼一次；0 是不貼，直接放著。
    let plays: Int

    /// 貼上去途中的樣子。
    private struct Pose {
        var scale: CGFloat = 1
        var rotation = Token.Manuscript.stampRotation
        var offset: CGFloat = 0
        var opacity: Double = 1
    }

    var body: some View {
        Image(Self.imageName)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .keyframeAnimator(initialValue: Pose(), trigger: plays) { image, pose in
                image
                    .scaleEffect(pose.scale)
                    .rotationEffect(.degrees(pose.rotation))
                    .offset(y: pose.offset)
                    .opacity(pose.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    MoveKeyframe(Token.Achievements.stickFromScale)
                    SpringKeyframe(1, duration: Token.Manuscript.stampSeconds, spring: Self.spring)
                }
                KeyframeTrack(\.rotation) {
                    MoveKeyframe(Token.Achievements.stickFromRotation)
                    SpringKeyframe(
                        Token.Manuscript.stampRotation,
                        duration: Token.Manuscript.stampSeconds,
                        spring: Self.spring
                    )
                }
                KeyframeTrack(\.offset) {
                    MoveKeyframe(Token.Achievements.stickFromOffset)
                    SpringKeyframe(0, duration: Token.Manuscript.stampSeconds, spring: Self.spring)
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
