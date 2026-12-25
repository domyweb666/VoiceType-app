import SwiftUI

/// 訂閱狀態頁：哪天扣多少、還有幾點、方案，管理訂閱和恢復購買。可以推進去，也可以放進 `NavigationStack`。
struct PlusStatusView: View {
    @State private var notice: PlusNotice?
    @State private var showsNothingFound = false
    @State private var managesSubscriptions = false
    @State private var isLoading = true

    private let store = PlusStore.shared

    init() {}

    var body: some View {
        ScrollView {
            VStack(spacing: Token.Space.l) {
                if let subscription = store.subscription {
                    sections(text(for: subscription))
                } else if isLoading {
                    ProgressView()
                } else {
                    card { restoreRow }
                }
                PlusLinks()
            }
            .padding(.horizontal, Token.Space.screen)
            .padding(.vertical, Token.Space.l)
        }
        .safeAreaInset(edge: .bottom) { noticeStrip }
        .background(Token.Colors.groupedBackground)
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

    private func text(for subscription: PlusSubscription) -> PlusStatusText {
        PlusStatusText(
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

/// 各張卡。
extension PlusStatusView {
    @ViewBuilder
    private func sections(_ text: PlusStatusText) -> some View {
        if let notice = text.notice {
            noticeCard(notice)
        }
        pointsCard(text.points)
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
            footnote(note)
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

    private func pointsCard(_ points: PlusStatusText.Points) -> some View {
        card {
            VStack(alignment: .leading, spacing: Token.Space.s) {
                footnote(points.caption)
                Text(points.headline)
                    .font(Token.Fonts.reviewTitle)
                if let fraction = points.fraction {
                    ProgressView(value: fraction)
                        .tint(Token.Colors.textPrimary)
                        .accessibilityHidden(true)
                }
                if let detail = points.detail {
                    Text(detail)
                        .font(Token.Fonts.secondary)
                }
                if let note = points.footnote {
                    footnote(note)
                }
            }
            .padding(.vertical, Token.Space.l)
            .accessibilityElement(children: .combine)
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

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(Token.Fonts.footnote)
            .foregroundStyle(Token.Colors.textSecondary)
    }
}
