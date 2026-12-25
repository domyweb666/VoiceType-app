import SwiftUI
import VeggieKit

/// 第一次要把文字送給 Claude 之前問一次（2026-12-20，Apple 審核指南 5.1.2(i)）。
/// 只講四件事：送什麼、送給誰、錄音不送、內容要自己查。兩顆鈕一樣大，選哪顆都能繼續用。
/// 「送給誰」「錄音不會送」照現在走哪條路講（`AIRoute`）。
struct AIConsentSheet: View {
    let onAgree: () -> Void
    let onDecline: () -> Void

    @ScaledMetric(relativeTo: .headline) private var circle = Token.Shape.reviewKindCircle

    static let title = "要把文字送給 Claude 整理嗎？"
    static let sentNote = "整理、取標題、改寫、看整篇、拆成幾篇、潤飾這段，都會送。"
        + "送的是口語稿、文字稿、自訂詞彙和你打的要求。錄音時也會一邊錄，一邊送轉好的字。"
    static let recipientNote = "Anthropic 公司的 Claude。從這支手機直接送過去，用你自己的金鑰，費用也算在那把金鑰上。"
    static let serverRecipientNote = "先經過芋音伺服器，再送給 Anthropic 公司的 Claude。芋音伺服器不存這些文字。"
    static let audioNote = "錄音在手機上轉成文字，檔案不會送給 Claude。"
    static let serverAudioNote = "錄音在手機上轉成文字，檔案不會送給芋音伺服器，也不會送給 Claude。"
    static let checkNote = "AI 會寫錯。稿子裡的事實、數字和人名，用之前自己查一次。"
    static let declineNote = "按「先不要」，錄音和轉文字照常能用，口語稿存好後錄音留 7 天。"
        + "之後想用，按任何一個 AI 功能，會再問你一次。"

    static func recipientNote(for route: AIRoute) -> String {
        route == .server ? serverRecipientNote : recipientNote
    }

    static func audioNote(for route: AIRoute) -> String {
        route == .server ? serverAudioNote : audioNote
    }

    var body: some View {
        let route = PlusStore.shared.route
        ScrollView {
            VStack(alignment: .leading, spacing: Token.Space.xl) {
                Text(Self.title)
                    .font(Token.Fonts.sectionTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                point("會送什麼", Self.sentNote, systemImage: "text.alignleft")
                point("送給誰", Self.recipientNote(for: route), systemImage: "paperplane")
                point("錄音不會送", Self.audioNote(for: route), systemImage: "waveform")
                point("內容要自己查", Self.checkNote, systemImage: "checklist")
                Text(Self.declineNote)
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textPrimary)
                privacyLink
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Token.Space.xl)
            .padding(.vertical, Token.Space.xxl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { buttons }
        .background(Token.Colors.groupedBackground)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Token.Shape.radiusSheet)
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
            Button("同意", action: onAgree)
                .buttonStyle(PrimaryButtonStyle())
            Button(action: onDecline) {
                Text("先不要")
                    .font(Token.Fonts.rowTitle)
                    .frame(maxWidth: .infinity, minHeight: Token.Shape.minTap)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(Token.Colors.link)
        }
        .padding(.horizontal, Token.Space.xl)
        .padding(.vertical, Token.Space.m)
        .background(Token.Colors.groupedBackground)
    }
}
