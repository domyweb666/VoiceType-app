import SwiftUI

/// 這支手機沒有內建的轉文字功能：訂了也轉不出字，所以不賣。別支手機訂過的可以恢復。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 底換成弧線那套，標題放弧線上面。
struct UnsupportedDeviceView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var notice: PlusNotice?
    @State private var showsNothingFound = false
    @State private var managesSubscriptions = false

    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = Token.Horizon.pageTitleSize

    private let store = PlusStore.shared

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView { content }
                .horizonPage()
                .scrollBounceBehavior(.basedOnSize)
                .safeAreaInset(edge: .bottom, spacing: .zero) { footer }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    PlusSheetToolbar(
                        isBusy: store.isBusy,
                        onClose: { dismiss() },
                        onRestore: restore
                    )
                }
        }
        .plusAccountDialogs(
            showsNothingFound: $showsNothingFound,
            managesSubscriptions: $managesSubscriptions
        )
        .presentationDetents([.large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
    }

    private var content: some View {
        VStack(spacing: Token.Space.l) {
            HorizonSky {
                IconCircle(
                    systemName: "iphone",
                    tint: Token.Horizon.line,
                    fill: Token.Horizon.ground
                )
                Text("這支手機不能轉文字")
                    .font(Token.Horizon.headline(titleSize))
                    .foregroundStyle(Token.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Token.Space.screen)
                    .accessibilityAddTraits(.isHeader)
            }
            paragraphs
        }
    }

    private var paragraphs: some View {
        VStack(alignment: .leading, spacing: Token.Space.l) {
            Text(
                "芋音用 iPhone 內建的功能把聲音轉成文字，這個機型沒有這項功能。"
                    + "訂了也轉不出字，所以不開放訂閱。"
            )
            Text("錄音照樣能錄，會留在待轉錄，不會不見。")
            Text(
                "在別支 iPhone 訂過的話，按右上角「恢復購買」。"
                    + "改寫、請 AI 看整篇只用到文字，在這支手機上可以用。"
            )
        }
        .font(Token.Fonts.body)
        .lineSpacing(Token.Space.lineSpacing)
        .foregroundStyle(Token.Colors.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Token.Space.screen)
        .padding(.bottom, Token.Space.l)
    }

    private var footer: some View {
        VStack(spacing: Token.Space.s) {
            if let notice {
                StatusStrip(glyph: notice.glyph, message: notice.message)
                    .accessibilityElement(children: .combine)
            }
            Button("知道了") { dismiss() }
                .buttonStyle(PlusFilledButtonStyle())
            PlusLinks()
        }
        .padding(.horizontal, Token.Space.screen)
        .padding(.top, Token.Space.s)
        .background(Token.Colors.groupedBackground)
    }

    private func restore() {
        notice = nil
        Task {
            let outcome = await store.restore()
            showsNothingFound = outcome == .nothing
            notice = PlusNotice(restore: outcome)
            if let notice {
                PlusSpeech.announce(notice.message)
            }
        }
    }
}
