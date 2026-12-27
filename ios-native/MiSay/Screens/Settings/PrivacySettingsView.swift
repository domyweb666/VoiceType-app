import SwiftUI
import VeggieKit

/// 設定 →「關於」→「隱私」（2026-12-22 米選放這裡；審核指南 5.1.1(ii)：同意過的要收得回來）。
/// 看得到現在同不同意把文字送給 Claude、收回同意，還有隱私權政策（有網址才出現）。
/// 以前存過自己的金鑰的人，在這裡刪（`OldAPIKeysSection`）。
/// 不放「同意」鈕：想同意就按任何一個 AI 功能，`AIConsentSheet` 把四件事講完才問。
struct PrivacySettingsView: View {
    static let title = "隱私"
    static let sectionTitle = "把文字送給 Claude"
    static let withdrawTitle = "收回同意"
    static let grantedNote = "你同意了。"
    static let declinedNote = "你沒有同意，文字不會送出去。"
    static let notAskedNote = "還沒問過你。第一次用 AI 功能之前會先問。"
    static let withdrawNote = "收回馬上停，整理、取標題、改寫都不做，錄音和轉文字照常。已經送出去的收不回來。"
        + "收回之後，只有口語稿的錄音 7 天後清，想留就到「進階」打開「錄音一直留著」。"
    static let askAgainNote = "之後想用，按任何一個 AI 功能，會再問你一次。"

    @State private var oldKeys = OldAPIKeys()

    /// 同意的人多看一段送了什麼、經過誰，跟第一次問的那張寫的一樣。
    static func statusNote(_ consent: AIConsent) -> String {
        switch consent {
        case .granted: grantedNote + AIConsentSheet.sentNote + AIConsentSheet.recipientNote
        case .declined: declinedNote
        case .notAsked: notAskedNote
        }
    }

    static func footnote(_ consent: AIConsent) -> String {
        consent == .granted ? withdrawNote : askAgainNote
    }

    var body: some View {
        let consent = AppSettings.shared.aiConsent
        Form {
            Section {
                Text(Self.statusNote(consent))
                    .foregroundStyle(Token.Colors.textPrimary)
                    .accessibilityIdentifier("privacy-consent-status")
                if consent == .granted {
                    Button(Self.withdrawTitle, role: .destructive) {
                        AppSettings.shared.declineAIConsent()
                    }
                    .tint(Token.Colors.danger)
                    .accessibilityIdentifier("privacy-withdraw-consent")
                }
            } header: {
                Text(Self.sectionTitle)
            } footer: {
                Text(Self.footnote(consent))
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
            .font(Token.Fonts.body)
            .listRowBackground(Token.Colors.rowBackground)
            if oldKeys.isStored {
                OldAPIKeysSection(keys: $oldKeys)
            }
            policySection
        }
        .veggieStyle(.misay)
        .scrollContentBackground(.hidden)
        .background(Token.Colors.groupedBackground)
        .navigationTitle(Self.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { oldKeys.reload() }
    }

    @ViewBuilder
    private var policySection: some View {
        if let url = VeggieConfig.misay.privacyURL {
            Section {
                Link(destination: url) {
                    VeggieRow(icon: "hand.raised", title: VeggieText.privacy, accessory: .external)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("privacy-policy")
            }
            .listRowBackground(Token.Colors.rowBackground)
        }
    }
}
