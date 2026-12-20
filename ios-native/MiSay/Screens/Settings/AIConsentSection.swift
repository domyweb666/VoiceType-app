import SwiftUI

/// 設定裡收回、重新給同意的那一列（2026-12-20）。打開等於同意，所以送什麼、送給誰一直寫在下面。
/// 關掉就擋住之後的請求，正在路上的也取消（`AppSettings.declineAIConsent`）。
struct AIConsentSection: View {
    static let title = "用 AI 整理和改寫"
    static let sentNote = "打開時，口語稿、文字稿、自訂詞彙和你打的要求，會從這支手機送到 Anthropic 公司的 Claude。"
        + "錄音時也會一邊錄，一邊送轉好的字。錄音檔不會送。"
    static let offNote = "關掉馬上停：錄音和轉文字照常，不再整理、改寫、取標題。已經送出去的收不回來。"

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
