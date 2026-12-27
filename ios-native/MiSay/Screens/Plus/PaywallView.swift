import StoreKit
import SwiftUI

/// 付費頁：最上面比較表，下面扣款時間軸、兩個方案、說明。放在 `.sheet` 裡，自己收掉。
/// 方案不先選好；哪天扣、扣多少、哪天以前取消，跟鈕一起固定在畫面底部。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 弧線上面只放「芋音 Plus」，捲上去換成導覽列中間那行；下面淡紫放白卡，字與順序沒動。
struct PaywallView: View {
    static let plansID = "plans"
    static let noticeID = "notice"
    private static let title = "芋音 Plus"
    /// 底部那塊高過半個畫面，使用條款那列才跟著內容捲。
    private static let maxFooterShare: CGFloat = 0.5

    @Environment(\.dismiss) var dismiss
    @Environment(\.purchase) var purchase
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @AccessibilityFocusState var focusedPlan: PlusPlan?

    @State var selectedPlan: PlusPlan?
    @State var notice: PlusNotice?
    @State var now = Date()
    @State var showsNothingFound = false
    /// 按下購買或恢復到結果講完之間。`store.isBusy` 慢半拍才變，連按兩下擋不住。
    @State var isWorking = false
    @State var coreHeight: CGFloat = .zero
    @State private var linksHeight = Token.Shape.minTap
    @State private var sheetHeight: CGFloat = .zero
    @State private var managesSubscriptions = false
    @State private var isLoading = true
    /// Apple 沒回答有沒有訂閱，就不能當成沒訂再賣一次。
    @State private var hasAppleAnswer = false
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = Token.Horizon.pageTitleSize

    let store = PlusStore.shared

    init() {}

    var text: PaywallText {
        PaywallText(offers: store.offers, selectedPlan: selectedPlan, now: now)
    }

    var stage: PaywallStage {
        PaywallStage.current(
            isSubscribed: store.subscription != nil,
            isLoading: isLoading,
            hasOffers: hasAppleAnswer && !store.offers.isEmpty,
            hasRules: store.status != nil
        )
    }

    /// 字很大時底部留給金額和鈕，提示改放在方案下面。
    var putsNoticeInContent: Bool {
        isLargeText && stage == .selling
    }

    var scrollsLinks: Bool {
        coreHeight + linksHeight > sheetHeight * Self.maxFooterShare
    }

    var isBusy: Bool {
        isWorking || store.isBusy
    }

    var isLargeText: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    var links: some View {
        PlusLinks()
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                linksHeight = height
            }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView { content }
                    .horizonPage(collapsedTitle: Self.title)
                    .safeAreaInset(edge: .bottom, spacing: .zero) { footer(proxy) }
                    .onChange(of: notice) { _, newNotice in
                        show(newNotice, with: proxy)
                    }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                PlusSheetToolbar(
                    isBusy: isBusy,
                    onClose: { dismiss() },
                    onRestore: restore
                )
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            sheetHeight = height
        }
        .plusAccountDialogs(
            showsNothingFound: $showsNothingFound,
            managesSubscriptions: $managesSubscriptions
        )
        .modifier(
            PaywallWatch(
                lines: spokenLines,
                isSubscribed: store.subscription != nil,
                staysOpen: isWorking || notice == .restored
            )
        )
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                now = Date()
            }
        }
        .task { await load() }
        .presentationDetents([.large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
    }

    /// 只有真的能買的時候才唸扣款那兩行。
    private var spokenLines: String {
        stage == .selling ? text.spokenLines : ""
    }

    func load() async {
        isLoading = true
        await store.ready()
        if !store.hasAnswer {
            await store.refresh()
        }
        hasAppleAnswer = store.hasAnswer
        if hasAppleAnswer, store.subscription == nil {
            await store.loadOffers()
        }
        if store.status == nil {
            await store.refreshStatus()
        }
        now = Date()
        isLoading = false
    }
}

/// 往上捲的那一塊。
extension PaywallView {
    private var content: some View {
        VStack(spacing: Token.Space.s) {
            HorizonSky {
                Text(Self.title)
                    .font(Token.Horizon.headline(titleSize))
                    .foregroundStyle(Token.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Token.Space.screen)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: Token.Space.m) {
                PlusComparisonTable(comparison: PlusComparison(rules: store.status?.rules))
                if stage == .selling, let rules = store.status?.rules {
                    selling(rules)
                }
                if scrollsLinks {
                    links
                }
            }
            .padding(.horizontal, Token.Space.screen)
            .padding(.bottom, Token.Space.l)
        }
    }

    @ViewBuilder
    private func selling(_ rules: PlusRules) -> some View {
        let steps = text.steps(rules: rules)
        if !steps.isEmpty {
            PlusTimeline(steps: steps)
        }
        plans
        if putsNoticeInContent {
            noticeStrip
                .scrollStop(Self.noticeID)
        }
        PaywallDetails(rules: rules)
    }

    private var plans: some View {
        VStack(spacing: Token.Space.s) {
            ForEach(store.offers, id: \.plan) { offer in
                PlusPlanRow(
                    offer: offer,
                    note: text.note(for: offer),
                    isSelected: offer.plan == selectedPlan
                ) {
                    selectedPlan = offer.plan
                    notice = nil
                }
                .accessibilityFocused($focusedPlan, equals: offer.plan)
            }
        }
        // 付款框開著的時候不能換方案：畫面上寫的會跟正在買的不一樣。
        .disabled(isBusy)
        .scrollStop(Self.plansID)
    }
}

private extension View {
    /// 用程式捲到這裡時，上緣停在弧線下面。捲上去後弧線蓋著最上面一截，直接停在頂上會被蓋住。
    func scrollStop(_ id: String) -> some View {
        let covered = Token.Horizon.pinnedTop + Token.Horizon.lineWidth
            + HorizonCurve.sag(width: Token.Horizon.designWidth)
        return padding(.top, covered)
            .id(id)
            .padding(.top, -covered)
    }
}

/// 畫面自己變的時候：扣款那兩行換了要唸出來；家人同意、別支手機買好了就收掉，不能再賣一次。
private struct PaywallWatch: ViewModifier {
    let lines: String
    let isSubscribed: Bool
    /// 買或恢復到一半的由按的那一邊收尾；恢復成功要先讓他看到「找到了」。
    let staysOpen: Bool

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .onChange(of: lines) { oldLines, newLines in
                if !oldLines.isEmpty, !newLines.isEmpty {
                    PlusSpeech.announce(newLines)
                }
            }
            .onChange(of: isSubscribed) { _, hasSubscription in
                if hasSubscription, !staysOpen {
                    dismiss()
                }
            }
    }
}
