import SwiftUI

/// 訂閱狀態頁：還有幾點、哪天扣多少、方案，管理訂閱和恢復購買。可以推進去，也可以放進 `NavigationStack`。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 弧線上面只放點數，弧線本身就是這一期還剩幾成；其他都在下面的白卡。
struct PlusStatusView: View {
    @State private var notice: PlusNotice?
    @State private var showsNothingFound = false
    @State private var managesSubscriptions = false
    @State private var isLoading = true
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = Token.Horizon.pageNumberSize

    private let store = PlusStore.shared

    init() {}

    var body: some View {
        ScrollView {
            VStack(spacing: Token.Space.s) {
                HorizonSky {
                    if let statusText {
                        pointsSky(statusText.points)
                    } else if isLoading {
                        ProgressView()
                            .frame(minHeight: Token.Shape.iconCircle)
                    }
                }
                VStack(spacing: Token.Space.l) {
                    if let statusText {
                        sections(statusText)
                    } else if !isLoading {
                        card { restoreRow }
                    }
                    PlusLinks()
                }
                .padding(.horizontal, Token.Space.screen)
                .padding(.bottom, Token.Space.l)
            }
        }
        .horizonPage(progress: statusText?.points.fraction)
        .safeAreaInset(edge: .bottom) { noticeStrip }
        .navigationTitle("芋音 Plus")
        .navigationBarTitleDisplayMode(.inline)
        .plusAccountDialogs(
            showsNothingFound: $showsNothingFound,
            managesSubscriptions: $managesSubscriptions
        )
        .task {
            await store.refreshAll()
            isLoading = false
        }
    }

    /// 沒有訂閱就沒有。
    private var statusText: PlusStatusText? {
        guard let subscription = store.subscription else {
            return nil
        }
        return PlusStatusText(
            subscription: subscription,
            status: store.isStatusCurrent ? store.status : nil,
            prices: subscription.prices(offers: store.offers)
        )
    }

    @ViewBuilder
    private var noticeStrip: some View {
        if let notice {
            StatusStrip(glyph: notice.glyph, message: notice.message, isFloating: true)
                .accessibilityElement(children: .combine)
                .padding(.horizontal, Token.Space.screen)
                .padding(.bottom, Token.Space.s)
        }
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

/// 弧線上面的點數。
extension PlusStatusView {
    private func pointsSky(_ points: PlusStatusText.Points) -> some View {
        VStack(spacing: Token.Space.xs) {
            if let number = points.number {
                skyCaption(points.caption + "還有")
                HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
                    Text(number)
                        .font(Token.Horizon.headline(numberSize))
                    Text("點")
                        .font(Token.Fonts.statValue)
                }
                // 字很大時數字不能換行，放不下就縮。
                .lineLimit(1)
                .minimumScaleFactor(Token.Horizon.labelMinScale)
            } else {
                skyCaption(points.caption)
                Text(points.headline)
                    .font(Token.Fonts.reviewTitle)
            }
            if let detail = points.detail {
                Text(detail)
                    .font(Token.Fonts.body)
            }
        }
        .foregroundStyle(Token.Colors.textPrimary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, Token.Space.screen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(points.spoken)
    }

    private func skyCaption(_ text: String) -> some View {
        Text(text)
            .font(Token.Fonts.rowTitle)
            .foregroundStyle(Token.Colors.textSecondary)
    }
}

/// 弧線下面的各張卡。
extension PlusStatusView {
    @ViewBuilder
    private func sections(_ text: PlusStatusText) -> some View {
        if let note = text.points.footnote {
            Text(note)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Horizon.groundSecondary)
                .multilineTextAlignment(.center)
                // 跟上面的點數合成一句唸過了。
                .accessibilityHidden(true)
        }
        if let notice = text.notice {
            noticeCard(notice)
        }
        if let nextCharge = text.nextChargeText {
            card {
                valueRow("方案", text.planText)
                separator
                valueRow("下次扣款", nextCharge)
            }
            card {
                manageRow
                separator
                restoreRow
            }
        } else {
            card {
                valueRow("方案", text.planText)
                separator
                restoreRow
            }
        }
        if let note = text.manageNote {
            footnote(note, color: Token.Horizon.groundSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Token.Space.l)
        }
    }

    private func noticeCard(_ notice: PlusStatusText.Notice) -> some View {
        card {
            VStack(alignment: .leading, spacing: Token.Space.s) {
                if let caption = notice.caption {
                    footnote(caption)
                }
                if let headline = notice.headline {
                    Text(headline)
                        .font(Token.Fonts.reviewTitle)
                }
                Text(notice.detail)
                    .font(Token.Fonts.secondary)
                Button(notice.buttonTitle) { managesSubscriptions = true }
                    .buttonStyle(PlusOutlineButtonStyle(isCompact: true))
                    .padding(.top, Token.Space.s)
            }
            .padding(.vertical, Token.Space.l)
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: .zero, content: content)
            .foregroundStyle(Token.Colors.textPrimary)
            .padding(.horizontal, Token.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Token.Colors.rowBackground,
                in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
            )
    }

    private func valueRow(_ title: String, _ value: String) -> some View {
        LabeledContent(title) {
            Text(value)
                .foregroundStyle(Token.Colors.textSecondary)
        }
        .font(Token.Fonts.body)
        .padding(.vertical, Token.Space.s)
        .frame(minHeight: Token.Shape.primaryTap)
    }

    private var manageRow: some View {
        actionRow(PlusStatusText.manage, systemImage: "arrow.up.right") {
            managesSubscriptions = true
        }
    }

    private var restoreRow: some View {
        actionRow("恢復購買", isWorking: store.isBusy, action: restore)
            .disabled(store.isBusy)
    }

    private func actionRow(
        _ title: String,
        systemImage: String? = nil,
        isWorking: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if isWorking {
                    ProgressView()
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(Token.Colors.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .font(Token.Fonts.body)
            .frame(minHeight: Token.Shape.primaryTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var separator: some View {
        Rectangle()
            .fill(Token.Colors.separator)
            .frame(height: Token.Shape.hairline)
    }

    private func footnote(
        _ text: String,
        color: Color = Token.Colors.textSecondary
    ) -> some View {
        Text(text)
            .font(Token.Fonts.footnote)
            .foregroundStyle(color)
    }
}
