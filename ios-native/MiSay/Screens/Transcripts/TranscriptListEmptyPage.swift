import SwiftUI

/// 一篇文字稿都沒有時的整頁（2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」）。
/// 跟首頁待機同一條低弧線、同三圈靜止的細弧。米嫌設計稿那隻芋頭太幼稚，要「專業生產力的感覺」，所以不放插圖。
struct TranscriptListEmptyPage: View {
    /// 垃圾桶有東西才給字；nil 是不放那顆鈕。
    let trashTitle: String?
    let onOpenHome: () -> Void
    let onOpenTrash: () -> Void

    @Environment(Recorder.self) private var recorder
    @ScaledMetric(relativeTo: .headline) private var actionWidth = Token.Horizon.emptyActionWidth

    var body: some View {
        GeometryReader { proxy in
            let metrics = horizonMetrics(in: proxy)
            HorizonLowLayout(
                horizon: HorizonContext(metrics: metrics, scene: .constant(.idle)),
                scene: .idle
            ) {
                // 跟首頁待機一樣上一份、下兩份空，大字離細弧遠一點。
                Spacer(minLength: Token.Space.l)
                HorizonHeadline(
                    title: "還沒有文字稿",
                    detail: "說完的字會排在這裡，最新的在最上面。"
                )
                Spacer(minLength: .zero)
                Spacer(minLength: .zero)
            } ground: {
                actions
            }
            .background {
                HorizonBackdrop(metrics: metrics, scene: .idle, recorder: recorder)
                    .ignoresSafeArea()
            }
        }
        .background(Token.Colors.groupedBackground)
    }

    /// 字放到最大時兩顆鈕會比弧線下面剩的地方高，所以讓它捲。
    private var actions: some View {
        ScrollView {
            VStack(spacing: Token.Space.s) {
                Button("去錄音", action: onOpenHome)
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: actionWidth)
                if let trashTitle {
                    Button(trashTitle, action: onOpenTrash)
                        .buttonStyle(TextButtonStyle())
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Token.Space.s)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func horizonMetrics(in proxy: GeometryProxy) -> HorizonMetrics {
        let insets = proxy.safeAreaInsets
        return HorizonMetrics(
            size: CGSize(
                width: proxy.size.width,
                height: insets.top + proxy.size.height + insets.bottom
            ),
            topInset: insets.top,
            bottomInset: insets.bottom
        )
    }
}
