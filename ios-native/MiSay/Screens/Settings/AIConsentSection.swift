import SwiftUI

/// 設定裡收回、重新給同意的那一列（2026-12-20）。打開等於同意，所以送什麼、送給誰一直寫在下面。
/// 關掉就擋住之後的請求，正在路上的也取消（`AppSettings.declineAIConsent`）。
struct AIConsentSection: View {
    static let title = "用 AI 整理和改寫"
    static let sentNote = "打開時，整理、取標題、改寫、看整篇、拆成幾篇、潤飾這段，都會把文字送到 Anthropic 公司的 Claude。"
        + "送的是口語稿、文字稿、自訂詞彙和你打的要求，從這支手機直接送。"
        + "錄音時也會一邊錄，一邊送轉好的字。錄音檔不會送。"
    static let offNote = "關掉馬上停，上面那些都不做，錄音和轉文字照常。已經送出去的收不回來。"
        + "關掉之後，只有口語稿的錄音 7 天後清，想留就到「進階」打開「錄音一直留著」。"

    var body: some View {
        Section {
            Toggle(Self.title, isOn: isOn)
                .tint(Token.Colors.link)
                .accessibilityIdentifier("settings-ai-consent")
        } footer: {
            VStack(alignment: .leading, spacing: Token.Space.s) {
                Text(Self.sentNote)
                Text(Self.offNote)
            }
            .font(Token.Fonts.footnote)
            .foregroundStyle(Token.Colors.textSecondary)
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    private var isOn: Binding<Bool> {
        Binding(
            get: { AppSettings.shared.aiConsent == .granted },
            set: { isOn in
                if isOn {
                    AppSettings.shared.grantAIConsent()
                } else {
                    AppSettings.shared.declineAIConsent()
                }
            }
        )
    }
}
