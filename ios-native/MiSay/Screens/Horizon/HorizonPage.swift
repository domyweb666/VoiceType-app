import SwiftUI

extension View {
    /// 套在 `ScrollView`、`List`、`Form` 上：上面米白、下面淡紫，中間一條深紫弧線跟著捲。
    /// 捲動內容的第一塊要放 `HorizonSky`，弧線的位置由它決定。
    /// - Parameters:
    ///   - progress: 弧線當進度用時走到幾成（0～1）；nil 是整條深紫。
    ///   - collapsedTitle: 天空捲走以後導覽列中間要出現的字；nil 是不管導覽列。
    func horizonPage(progress: Double? = nil, collapsedTitle: String? = nil) -> some View {
        modifier(HorizonPage(progress: progress, collapsedTitle: collapsedTitle))
    }

    /// 貼在螢幕底的那塊（`safeAreaInset` 的內容）：淡紫底，上緣是弧線。
    func horizonShelf(progress: Double? = nil) -> some View {
        modifier(HorizonShelf(progress: progress))
    }
}

/// 弧線上面米白的那塊，放這頁最重要的一件事。自己留好弧線兩端垂下來的空間，下面的內容直接接著排。
struct HorizonSky<Content: View>: View {
    /// 內容的底到弧線。貼紙要站在弧線上時給 0。
    var gap = Token.Horizon.raisedGap
    @ViewBuilder let content: () -> Content

    @Environment(HorizonCrest.self) private var crest: HorizonCrest?
    @State private var width = Token.Horizon.designWidth

    var body: some View {
        VStack(spacing: .zero) {
            VStack(spacing: Token.Space.s, content: content)
                .frame(maxWidth: .infinity)
                .padding(.bottom, gap)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .global).maxY
                } action: { bottom in
                    crest?.skyMoved(to: bottom)
                }
            Color.clear
                .frame(height: HorizonCurve.sag(width: width) + Token.Horizon.lineWidth)
                .accessibilityHidden(true)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width = $0 }
        .onAppear { crest?.skyReturned() }
        .onDisappear { crest?.skyLeft() }
    }
}

private struct HorizonPage: ViewModifier {
    let progress: Double?
    let collapsedTitle: String?

    @State private var crest = HorizonCrest()

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .environment(crest)
            .background { HorizonGround(crest: crest, progress: progress) }
            .overlay { HorizonCap(crest: crest, progress: progress) }
            .toolbar {
                if let collapsedTitle {
                    ToolbarItem(placement: .principal) {
                        CollapsedTitle(crest: crest, title: collapsedTitle)
                    }
                }
            }
    }
}

/// 內容後面的底：米白、淡紫大圓、弧線。
private struct HorizonGround: View {
    let crest: HorizonCrest
    let progress: Double?

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top + crest.top
            let radius = HorizonCurve.radius(width: proxy.size.width)
            ZStack {
                Token.Colors.groupedBackground
                HorizonDisc(top: top, radius: radius)
                    .fill(Token.Horizon.ground)
                HorizonLine(top: top, width: proxy.size.width, progress: progress)
            }
            // 大圓比螢幕寬很多，不裁的話換頁時會染到前一頁。
            .clipped()
            .ignoresSafeArea()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minY
        } action: { crest.barMoved(to: $0) }
        .accessibilityHidden(true)
    }
}

/// 天空捲走以後蓋在內容上面的那一截，內容才不會從導覽列底下透出來。
private struct HorizonCap: View {
    let crest: HorizonCrest
    let progress: Double?

    var body: some View {
        GeometryReader { proxy in
            if crest.isPinned {
                let top = proxy.safeAreaInsets.top + crest.top
                let radius = HorizonCurve.radius(width: proxy.size.width)
                ZStack {
                    HorizonCapShape(top: top, radius: radius)
                        .fill(Token.Colors.groupedBackground)
                    HorizonLine(top: top, width: proxy.size.width, progress: progress)
                }
                .ignoresSafeArea()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 弧線以上的那一塊：上緣到弧線。
private struct HorizonCapShape: Shape {
    let top: CGFloat
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let sky = CGRect(
            x: rect.minX,
            y: rect.minY,
            width: rect.width,
            height: top + HorizonCurve.sag(width: rect.width)
        )
        return Path(sky).subtracting(HorizonDisc(top: top, radius: radius).path(in: rect))
    }
}

/// 弧線本身。當進度用時先畫一條淺的，走過的那段再蓋上深紫。
private struct HorizonLine: View {
    let top: CGFloat
    let width: CGFloat
    let progress: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let radius = HorizonCurve.radius(width: width)
        let share = progress.map { HorizonCurve.arcShare(of: $0, width: width) } ?? 1
        ZStack {
            if progress != nil {
                HorizonArc(top: top, radius: radius, share: 1)
                    .stroke(Token.Horizon.track, lineWidth: Token.Horizon.lineWidth)
            }
            HorizonArc(top: top, radius: radius, share: share)
                .stroke(
                    Token.Horizon.line,
                    style: StrokeStyle(lineWidth: Token.Horizon.lineWidth, lineCap: .round)
                )
                .animation(Token.Horizon.rise(reduceMotion), value: share)
        }
    }
}

private struct HorizonShelf: ViewModifier {
    let progress: Double?

    func body(content: Content) -> some View {
        content
            .padding(.top, Token.Horizon.lineWidth + Token.Space.m)
            .frame(maxWidth: .infinity)
            .background {
                GeometryReader { proxy in
                    let top = Token.Horizon.lineWidth / 2
                    ZStack {
                        HorizonDisc(
                            top: top,
                            radius: HorizonCurve.radius(width: proxy.size.width)
                        )
                        .fill(Token.Horizon.ground)
                        HorizonLine(top: top, width: proxy.size.width, progress: progress)
                    }
                }
                .ignoresSafeArea(edges: .bottom)
                .accessibilityHidden(true)
            }
    }
}

/// 天空還在的時候大字自己會講，導覽列中間不用重複。
private struct CollapsedTitle: View {
    let crest: HorizonCrest
    let title: String

    var body: some View {
        Text(title)
            .font(Token.Fonts.rowTitle)
            .foregroundStyle(Token.Colors.textPrimary)
            .opacity(crest.isPinned ? 1 : 0)
    }
}
