import SwiftUI
import VeggieKit

/// 第一次要把文字送給 Claude 之前問一次（2026-12-20，Apple 審核指南 5.1.2(i)）。
/// 2026-12-27 米：「換成短版」（字太多會讓人走掉）：先開半頁，只講經過誰、送給誰、錄音不送；
/// 四件事的細節收進「看會送哪些內容」。「先不要」改成一行字，但一定要看得到、按得到，沒得選就不算同意。
struct AIConsentSheet: View {
    let onAgree: () -> Void
    let onDecline: () -> Void

    @ScaledMetric(relativeTo: .headline) private var circle = Token.Shape.reviewKindCircle
    @State private var showsDetails = false
    @State private var detent = PresentationDetent.medium

    static let title = "要讓 AI 幫你整理嗎？"
    static let summary = "文字會經過芋音伺服器，送給 Anthropic 公司的 Claude，整理成文字稿。"
        + "錄音留在手機裡，不會送出去。"
    static let agreeTitle = "同意，開始整理"
    static let detailsTitle = "看會送哪些內容"
    static let sentNote = "整理、取標題、改寫、看整篇、拆成幾篇、潤飾這段，都會送。"
        + "送的是口語稿、文字稿、自訂詞彙和你打的要求。錄音時也會一邊錄，一邊送轉好的字。"
    static let recipientNote = "先經過芋音伺服器，再送給 Anthropic 公司的 Claude。芋音伺服器不存這些文字。"
    static let audioNote = "錄音在手機上轉成文字，檔案不會送給芋音伺服器，也不會送給 Claude。"
    static let checkNote = "AI 會寫錯。稿子裡的事實、數字和人名，用之前自己查一次。"
    static let declineNote = "按「先不要」，錄音和轉文字照常能用，口語稿存好後錄音留 7 天。"
        + "之後想用，按任何一個 AI 功能，會再問你一次。"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Token.Space.xl) {
                Text(Self.title)
                    .font(Token.Fonts.sectionTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(Self.summary)
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.textPrimary)
                if showsDetails {
                    details
                } else {
                    detailsButton
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Token.Space.xl)
            .padding(.vertical, Token.Space.xxl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { buttons }
        .background(Token.Colors.groupedBackground)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Token.Shape.radiusSheet)
    }

    /// 點了就把這張拉高、細節接在下面，不另外開一頁。
    private var detailsButton: some View {
        Button {
            showsDetails = true
            detent = .large
        } label: {
            HStack(spacing: Token.Space.xs) {
                Text(Self.detailsTitle)
                Image(systemName: "chevron.right")
                    .font(Token.Fonts.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(Token.Fonts.secondary)
            .foregroundStyle(Token.Colors.textSecondary)
            .frame(minHeight: Token.Shape.minTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ai-consent-details")
    }

    @ViewBuilder
    private var details: some View {
        point("會送什麼", Self.sentNote, systemImage: "text.alignleft")
        point("送給誰", Self.recipientNote, systemImage: "paperplane")
        point("錄音不會送", Self.audioNote, systemImage: "waveform")
        point("內容要自己查", Self.checkNote, systemImage: "checklist")
        Text(Self.declineNote)
            .font(Token.Fonts.secondary)
            .foregroundStyle(Token.Colors.textPrimary)
        privacyLink
    }

    private func point(_ title: String, _ detail: String, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: Token.Space.m) {
            Image(systemName: systemImage)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.link)
                .frame(width: circle, height: circle)
                .background(Token.Colors.accentSoft, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                Text(title)
                    .font(Token.Fonts.rowTitle)
                Text(detail)
                    .font(Token.Fonts.secondary)
            }
            .foregroundStyle(Token.Colors.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var privacyLink: some View {
        if let url = VeggieConfig.misay.privacyURL {
            Link(VeggieText.privacy, destination: url)
                .font(Token.Fonts.secondary)
                .tint(Token.Colors.link)
                .frame(minHeight: Token.Shape.minTap)
        }
    }

    private var buttons: some View {
        VStack(spacing: Token.Space.s) {
            Button(Self.agreeTitle, action: onAgree)
                .buttonStyle(PrimaryButtonStyle())
            Button(action: onDecline) {
                Text("先不要")
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: Token.Shape.minTap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Token.Space.xl)
        .padding(.vertical, Token.Space.m)
        .background(Token.Colors.groupedBackground)
    }
}
