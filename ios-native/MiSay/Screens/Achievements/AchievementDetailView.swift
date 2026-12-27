import SwiftUI

/// 一張貼紙的詳情：日期膠囊、名稱、條件、大貼紙、「關閉」。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：字在弧線上面的米白，貼紙在下面的淡紫。
/// 大貼紙可以用手指拖著轉（有上限角度，放開彈回），一條斜的反光跟著角度走、只落在貼紙上。
/// 拿到了還沒看過的，打開時貼紙「啪」貼上來，這次就算看過。減少動態開著：不轉、不貼、不出提示字。
struct AchievementDetailView: View {
    let item: AchievementProgress
    let isFresh: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 已經貼好了。新拿到的一開始是 false，打開時貼上來
    @State private var isStuck: Bool
    @State private var tilt = StickerTilt.rest
    /// 這次拖動開始時的角度；沒在拖是 nil
    @State private var dragStart: StickerTilt?

    init(item: AchievementProgress, isFresh: Bool) {
        self.item = item
        self.isFresh = isFresh
        _isStuck = State(initialValue: !isFresh)
    }

    var body: some View {
        page
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .horizonPage()
            .onAppear(perform: appear)
    }

    /// 字放到最大時一個螢幕放不下，才讓它捲；平常不捲，上下拖才會轉貼紙。
    @ViewBuilder
    private var page: some View {
        if typeSize.isAccessibilitySize {
            ScrollView { column }
        } else {
            column
        }
    }

    private var column: some View {
        VStack(spacing: .zero) {
            HorizonSky { heading }
            VStack(spacing: .zero) {
                stage
                if !reduceMotion {
                    Text(item.isUnlocked ? "拖著轉轉看，光會跟著走" : "還沒拿到，也可以拿起來轉")
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Horizon.groundSecondary)
                        .padding(.bottom, Token.Space.m)
                        .accessibilityHidden(true)
                }
                closeButton
            }
            .padding(.horizontal, Token.Space.xl)
            .padding(.bottom, Token.Space.l)
        }
    }

    /// 弧線上面：日期膠囊、名稱、條件。
    private var heading: some View {
        VStack(spacing: .zero) {
            datePill
            Text(item.achievement.title)
                .font(Token.Fonts.largeTitle)
                .foregroundStyle(Token.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Token.Space.xl)
                .accessibilityAddTraits(.isHeader)
            Text(item.achievement.detail)
                .font(Token.Fonts.body)
                .foregroundStyle(Token.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Token.Space.s)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Token.Space.xl)
        .padding(.top, Token.Space.xxl)
    }

    /// 「2026/12/13 拿到」「6／10」「還沒拿到」
    private var datePill: some View {
        let text = if let unlockedAt = item.unlockedAt {
            AchievementCard.day(unlockedAt) + " 拿到"
        } else if item.achievement.goal > 1 {
            AchievementCard.count(item)
        } else {
            "還沒拿到"
        }
        let color = item.isUnlocked ? Token.Horizon.line : Token.Colors.textSecondary
        return Text(text)
            .font(Token.Fonts.footnote.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, Token.Space.m)
            .padding(.vertical, Token.Space.xs)
            .overlay {
                Capsule()
                    .strokeBorder(color, lineWidth: Token.Achievements.pillLine)
            }
    }

    /// 放大貼紙的地方。整塊都能拖（手指不用剛好按在貼紙上）
    private var stage: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height, Token.Achievements.detailStickerMax)
            sticker(side)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(minHeight: Token.Achievements.detailStageMin)
        .contentShape(Rectangle())
        .gesture(turn, including: reduceMotion ? .none : .all)
    }

    private func sticker(_ side: CGFloat) -> some View {
        StickerView(item: item, height: side)
            .overlay { glare }
            .rotationEffect(.degrees(Token.Achievements.restRotation))
            .rotation3DEffect(
                .degrees(tilt.y),
                axis: (x: 0, y: 1, z: 0),
                perspective: Token.Achievements.perspective
            )
            .rotation3DEffect(
                .degrees(tilt.x),
                axis: (x: 1, y: 0, z: 0),
                perspective: Token.Achievements.perspective
            )
            .scaleEffect(isStuck ? 1 : Token.Achievements.stickFromScale)
            .rotationEffect(.degrees(isStuck ? 0 : Token.Achievements.stickFromRotation))
            .offset(y: isStuck ? 0 : Token.Achievements.stickFromOffset)
            .opacity(isStuck ? 1 : 0)
    }

    /// 反光：一條斜的亮帶，左右轉時從一邊掃到另一邊；用貼紙圖本身當遮罩，只亮在貼紙形狀上。
    private var glare: some View {
        let center = StickerTilt.glareCenter(forTurn: tilt.y)
        return LinearGradient(
            stops: StickerTilt.glareStops,
            startPoint: UnitPoint(x: center - StickerTilt.glareSpan, y: 0),
            endPoint: UnitPoint(x: center + StickerTilt.glareSpan, y: 1)
        )
        .mask {
            Image(item.achievement.imageName)
                .resizable()
                .scaledToFit()
        }
        .opacity(item.isUnlocked ? 1 : StickerTilt.lockedGlareOpacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 拖著轉：只有一個 DragGesture(minimumDistance: 0)，不疊點擊手勢（豆鍵試過疊了要拖很遠才轉）。
    /// 上下拖轉 X 軸、左右拖轉 Y 軸，各自有上限；放開彈回原本的角度。
    private var turn: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = dragStart ?? tilt
                if dragStart == nil {
                    dragStart = tilt
                }
                tilt = StickerTilt(
                    x: start.x - value.translation.height * Token.Achievements.tiltPerPoint,
                    y: start.y + value.translation.width * Token.Achievements.tiltPerPoint
                )
            }
            .onEnded { _ in
                dragStart = nil
                withAnimation(Token.Achievements.settle) {
                    tilt = .rest
                }
            }
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Text("關閉")
                .font(Token.Fonts.rowTitle)
                .foregroundStyle(Token.Colors.onAccent)
                .frame(maxWidth: .infinity, minHeight: Token.Shape.primaryTap)
                .background(Token.Horizon.line, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// 打開了：拿到的這張算看過（不再掛「新」）；新拿到的貼上來。
    private func appear() {
        if item.isUnlocked {
            AchievementLedger().markSeen(item.id)
        }
        guard !isStuck else {
            return
        }
        if reduceMotion {
            isStuck = true
        } else {
            withAnimation(Token.Achievements.stick) {
                isStuck = true
            }
        }
    }
}

/// 大貼紙的角度（度）。沒人碰時微微斜著放；拖的時候兩個軸都夾在上限裡。
struct StickerTilt: Equatable {
    static let rest = StickerTilt(x: Token.Achievements.restTiltX, y: Token.Achievements.restTiltY)
    /// 反光帶：中間亮、兩邊淡掉；整條比貼紙寬，轉到底就掃出貼紙外
    static let glareStops: [Gradient.Stop] = [
        .init(color: Token.Achievements.glare.opacity(0), location: 0.4),
        .init(color: Token.Achievements.glare.opacity(0.5), location: 0.485),
        .init(color: Token.Achievements.glare.opacity(0.12), location: 0.51),
        .init(color: Token.Achievements.glare.opacity(0), location: 0.58),
    ]
    static let glareSpan = 1.36
    /// 正放時亮帶中心在貼紙寬度的哪裡；轉到上限時往旁邊移多少（照豆鍵原型換算）
    static let glareMiddle = 0.4925
    static let glareSweep = 0.9
    static let lockedGlareOpacity = 0.35

    let x: Double
    let y: Double

    init(x: Double, y: Double) {
        self.x = Self.clamp(x)
        self.y = Self.clamp(y)
    }

    static func clamp(_ degrees: Double) -> Double {
        min(Token.Achievements.tiltLimit, max(-Token.Achievements.tiltLimit, degrees))
    }

    /// 左右轉到底（±上限）時，亮帶中心從貼紙左外側掃到右外側
    static func glareCenter(forTurn degrees: Double) -> Double {
        glareMiddle + glareSweep * clamp(degrees) / Token.Achievements.tiltLimit
    }
}
