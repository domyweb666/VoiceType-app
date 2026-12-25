import StoreKit
import SwiftUI

/// 固定在畫面底部的那一塊：提示、哪天扣多少、哪天以前取消、鈕、使用條款。
extension PaywallView {
    func footer(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: Token.Space.xs) {
            footerCore(proxy)
                .onGeometryChange(for: CGFloat.self) { geometry in
                    geometry.size.height
                } action: { height in
                    coreHeight = height
                }
            if !scrollsLinks {
                links
            }
        }
        .padding(.horizontal, Token.Space.screen)
        .padding(.top, Token.Space.s)
        .frame(maxWidth: .infinity)
        .background(Token.Colors.groupedBackground)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Token.Colors.separator)
                .frame(height: Token.Shape.hairline)
        }
    }

    private func footerCore(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: Token.Space.s) {
            if !putsNoticeInContent {
                noticeStrip
            }
            switch stage {
            case .loading:
                ProgressView()
                    .frame(minHeight: Token.Shape.minTap)
            case .subscribed:
                EmptyView()
            case .noPrice:
                unavailable("連不上 App Store，讀不到價格，現在還不能買。")
            case .noRules:
                unavailable(PlusStatusText.offlineNote)
            case .selling:
                chargeLines
                sellingButton(proxy)
            }
        }
    }

    @ViewBuilder
    var noticeStrip: some View {
        if let notice {
            StatusStrip(glyph: notice.glyph, message: notice.message)
                .accessibilityElement(children: .combine)
                .id(Self.noticeID)
        }
    }

    @ViewBuilder
    private func unavailable(_ message: String) -> some View {
        StatusStrip(glyph: .failed, message: message)
            .accessibilityElement(children: .combine)
        Button("再試一次") {
            Task { await load() }
        }
        .buttonStyle(TextButtonStyle())
        .disabled(isBusy)
    }

    private var chargeLines: some View {
        VStack(spacing: .zero) {
            if let line = text.chargeLine {
                Text(line)
                    .bold()
            }
            if let line = text.cancelLine {
                Text(line)
            }
        }
        .font(Token.Fonts.secondary)
        .foregroundStyle(Token.Colors.textPrimary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func sellingButton(_ proxy: ScrollViewProxy) -> some View {
        if let offer = text.selectedOffer {
            Button(text.buttonTitle) { buy(offer) }
                .buttonStyle(PlusFilledButtonStyle())
                .disabled(isBusy)
        } else {
            Button {
                showPlans(with: proxy)
            } label: {
                HStack(spacing: Token.Space.s) {
                    Text(text.buttonTitle)
                    Image(systemName: "arrow.down")
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(PlusOutlineButtonStyle())
            .accessibilityHint("跳到方案")
        }
    }
}

/// 按下去之後。
extension PaywallView {
    /// 還沒選方案：只捲過去、把讀屏焦點放到第一個方案。不代選，不叫付款框。
    /// 不給 `anchor` 就是「看得到就不捲」；字很大時兩個方案比畫面高，從上緣開始看。
    private func showPlans(with proxy: ScrollViewProxy) {
        withAnimation(Token.Motion.sheetRise(reduceMotion)) {
            proxy.scrollTo(Self.plansID, anchor: isLargeText ? .top : nil)
        }
        focusedPlan = store.offers.first?.plan
    }

    /// 頁面開著過了午夜，畫面上的日期就是昨天算的：先換成今天的給他看，再按一次才買。
    private func buy(_ offer: PlusOffer) {
        guard !isBusy else {
            return
        }
        let today = Date()
        guard text.dates.calendar.isDate(now, inSameDayAs: today) else {
            now = today
            return
        }
        notice = nil
        isWorking = true
        Task {
            let outcome = await store.buy(offer) { try await purchase($0) }
            isWorking = false
            if store.subscription != nil {
                dismiss()
            } else {
                notice = PlusNotice(purchase: outcome)
            }
        }
    }

    func restore() {
        guard !isBusy else {
            return
        }
        notice = nil
        isWorking = true
        Task {
            let outcome = await store.restore()
            isWorking = false
            showsNothingFound = outcome == .nothing
            notice = PlusNotice(restore: outcome)
        }
    }

    func show(_ newNotice: PlusNotice?, with proxy: ScrollViewProxy) {
        guard let newNotice else {
            return
        }
        PlusSpeech.announce(newNotice.message)
        if putsNoticeInContent {
            withAnimation(Token.Motion.sheetRise(reduceMotion)) {
                proxy.scrollTo(Self.noticeID)
            }
        }
    }
}
