import SwiftUI

/// 文字稿頁底下「AI」那顆升起來的面板（2026-12-15 米選文字稿頁 V2）：整篇要叫 AI 做的事收在這裡，
/// 上半六種改寫，下半這篇本身（看整篇、拆篇、再整理），右上「⋯」只剩這篇的資料。
/// 這張只負責選：點了交回詳情頁，等這張收好才開那件事自己的頁，兩張頁不疊著升。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 標題與點數那句在弧線上面，兩張白卡在淡紫上。
struct TranscriptAIPanel: View {
    enum Choice {
        /// `points` 是按的那一刻那一列寫的點數，送的時候照這個。
        case rewrite(RewriteKind, points: Int?)
        /// 開改寫那張頁看改寫好的、改寫中的，不送新的。
        case rewrites
        case review
        case split
        case repolish
        /// 免費版按了標 Plus 的，或「看方案」。
        case plans
    }

    /// 改寫、看整篇、拆篇、再整理都從這份字算點數，也是送出去的那份。
    let text: String
    let canRewrite: Bool
    /// 「改寫（2 份）」「改寫中：電子報」；沒改寫過也沒在改是 nil，不出現。
    let rewritesTitle: String?
    /// 還沒有文字稿的篇沒有稿可以看、可以拆。
    let hasDraft: Bool
    let canReadDraft: Bool
    /// 沒有更強的潤飾可換是 nil，不出現。
    let repolishStyle: PolishStyle?
    let canRepolish: Bool
    /// 上次「再整理一次」做到一半的那一輪，接著做扣得比較少。
    let repolishRound: TidyRound?
    let onChoose: (Choice) -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = Token.Horizon.pageTitleSize

    /// 一項都按不了，底下那顆就變淡。
    var hasEnabledItem: Bool {
        canRewrite || rewritesTitle != nil || (hasDraft && canReadDraft)
            || (repolishStyle != nil && canRepolish)
    }

    /// 這篇做每件事要扣的點數；不該寫就都是 nil。
    private struct Prices {
        let rewrite: Int?
        var review: Int?
        var split: Int?
        var tidy: Int?
    }

    private var quote: PlusQuote {
        .current
    }

    /// 只算看得到的列：沒出現的列不夠扣，上面不用講。
    private var prices: Prices {
        Prices(
            rewrite: quote.points(for: .rewrite, text: text),
            review: hasDraft ? quote.points(for: .review, text: text) : nil,
            split: hasDraft ? quote.points(for: .split, text: text) : nil,
            tidy: repolishStyle == nil
                ? nil : quote.tidyPoints(for: text, resuming: repolishRound)
        )
    }

    var body: some View {
        let costs = prices
        let notice = quote.notice(
            costs: [costs.rewrite, costs.review, costs.split, costs.tidy]
        )
        List {
            HorizonSkySection { sky(notice) }

            Section {
                ForEach(RewriteKind.allCases) { kindRow($0, points: costs.rewrite) }
                if let rewritesTitle {
                    actionRow(rewritesTitle, systemImage: "square.stack", choice: .rewrites)
                }
            } header: {
                sectionTitle("改寫成別的文體，會另外存一份")
            }
            .listRowBackground(Token.Colors.rowBackground)

            if hasDraft || repolishStyle != nil {
                Section {
                    draftRows(costs)
                } header: {
                    sectionTitle("這篇本身")
                }
                .listRowBackground(Token.Colors.rowBackground)
            }
        }
        .font(Token.Fonts.body)
        .horizonPage()
        // 這張沒有導覽列：往上捲時弧線停在拉把下面，不跟拉把疊在一起。
        .safeAreaPadding(.top, Token.Space.l)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
    }

    @ViewBuilder
    private func draftRows(_ prices: Prices) -> some View {
        if hasDraft {
            actionRow(
                "請 AI 看整篇",
                systemImage: "text.magnifyingglass",
                detail: "下標題、看開頭",
                isEnabled: canReadDraft && quote.canAfford(prices.review),
                badge: quote.badge(prices.review, isEach: true),
                spoken: quote.spoken("請 AI 看整篇", points: prices.review, isEach: true),
                choice: quote.needsPlan ? .plans : .review
            )
            actionRow(
                "拆成幾篇",
                systemImage: "scissors",
                isEnabled: canReadDraft && quote.canAfford(prices.split),
                badge: quote.badge(prices.split),
                spoken: quote.spoken("拆成幾篇", points: prices.split),
                choice: quote.needsPlan ? .plans : .split
            )
        }
        if let repolishStyle {
            actionRow(
                "再整理一次",
                systemImage: "arrow.clockwise",
                detail: quote.monthlyNote ?? "用「\(repolishStyle.title)」",
                isEnabled: canRepolish && quote.canAfford(prices.tidy),
                // 免費版也能整理，不標 Plus。
                badge: quote.needsPlan ? nil : quote.badge(prices.tidy),
                spoken: quote.needsPlan
                    ? "再整理一次" : quote.spoken("再整理一次", points: prices.tidy),
                choice: .repolish
            )
        }
    }

    /// 名稱粗字、說明一行灰字，跟改寫那張頁的六種同一套說明。
    private func kindRow(_ kind: RewriteKind, points: Int?) -> some View {
        let isEnabled = canRewrite && quote.canAfford(points)
        return Button {
            onChoose(quote.needsPlan ? .plans : .rewrite(kind, points: points))
        } label: {
            HStack(spacing: Token.Space.m) {
                VStack(alignment: .leading, spacing: Token.Space.xs) {
                    Text(kind.title)
                        .font(Token.Fonts.rowTitle)
                        .foregroundStyle(Token.Colors.textPrimary)
                        .accessibilityLabel(quote.spoken(kind.title, points: points))
                    Text(kind.summary)
                        .font(Token.Fonts.secondary)
                        .foregroundStyle(Token.Colors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let badge = quote.badge(points) {
                    PlusQuoteBadge(text: badge)
                }
            }
            .contentShape(Rectangle())
            // 字色寫死了，按不了時系統不會自己變淡。
            .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
        }
        .disabled(!isEnabled)
    }

    private func actionRow(
        _ title: String,
        systemImage: String,
        detail: String? = nil,
        isEnabled: Bool = true,
        badge: String? = nil,
        spoken: String? = nil,
        choice: Choice
    ) -> some View {
        Button {
            onChoose(choice)
        } label: {
            HStack(spacing: Token.Space.m) {
                // 右邊要放點數時，說明排到名稱下面。
                let isStacked = badge != nil || quote.needsPlan
                VStack(alignment: .leading, spacing: Token.Space.xs) {
                    Label(title, systemImage: systemImage)
                        .foregroundStyle(Token.Colors.textPrimary)
                        .accessibilityLabel(spoken ?? title)
                    if isStacked {
                        detailText(detail)
                    }
                }
                Spacer()
                if !isStacked {
                    detailText(detail)
                }
                if let badge {
                    PlusQuoteBadge(text: badge)
                }
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : Token.Motion.disabledOpacity)
        }
        .disabled(!isEnabled)
    }

    @ViewBuilder
    private func detailText(_ detail: String?) -> some View {
        if let detail {
            Text(detail)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textSecondary)
        }
    }
}

/// 弧線上面那塊，與兩張白卡上面的小標。
private extension TranscriptAIPanel {
    @ViewBuilder
    func sky(_ notice: PlusQuote.Notice?) -> some View {
        Text("整篇交給 AI")
            .font(Token.Horizon.headline(titleSize))
            .foregroundStyle(Token.Colors.textPrimary)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Token.Space.screen)
            .padding(.top, Token.Space.s)
        if let notice {
            // 放不下一行時，「看方案」換到下一行。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Token.Space.s) { noticeParts(notice) }
                VStack(spacing: .zero) { noticeParts(notice) }
            }
            .padding(.horizontal, Token.Space.screen)
        }
    }

    /// 天空裡要置中，清單用的 `PlusQuoteNotice` 是靠左撐滿的，所以另外排。
    @ViewBuilder
    func noticeParts(_ notice: PlusQuote.Notice) -> some View {
        Text(notice.message)
            .font(Token.Fonts.secondary)
            .foregroundStyle(Token.Colors.textSecondary)
            .multilineTextAlignment(.center)
        if notice.offersPlans {
            Button {
                onChoose(.plans)
            } label: {
                Text(PlusQuote.plansTitle)
                    .font(Token.Fonts.secondary.weight(.semibold))
                    .underline()
                    .foregroundStyle(Token.Colors.textPrimary)
                    .frame(minHeight: Token.Shape.minTap)
                    .contentShape(Rectangle())
            }
            // 清單的一列裡有鈕時，不寫這個整列都會變成那顆鈕。
            .buttonStyle(.borderless)
        }
    }

    func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(Token.Fonts.footnote.weight(.semibold))
            .foregroundStyle(Token.Horizon.groundSecondary)
            .textCase(nil)
    }
}
