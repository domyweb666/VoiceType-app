import SwiftUI

/// 設定 →「Claude 金鑰」子頁（片 B3；2026-12-10 潤飾改 Claude，這頁存的換成 Claude 的金鑰）。2026-11-08 設定頁簡化時從第一層搬進來。
/// 金鑰只在這一頁看得到，而且預設遮住（安全標準一）。存進 M6、驗證走 M11，這頁不碰網路也不碰 Keychain 細節。
/// 2026-12-09 改版第 3 項（U3c）：沒金鑰時第一列是「去拿金鑰」；存過時頂上先講能不能用，
/// 「刪除金鑰」搬到卡外自己一張、按了先問一次。
struct APIKeySettingsView: View {
    private let keyStore = APIKeyStore(.claude)
    private let keyHealth = APIKeyHealth()
    @State private var keyText = ""
    @State private var isRevealed = false
    @State private var isVerifying = false
    @State private var status: SettingsView.KeyStatus?
    /// Keychain 裡存著的那把；沒存過、刪掉了是 nil。決定頂上那列寫什麼、刪除卡在不在。
    @State private var savedKey: String?
    @State private var hasLoaded = false
    /// 下面三個給 `+Sections` 畫頂上那列與刪除卡。
    @State var health = APIKeyHealth.Status.notSet
    @State var lastSucceededAt: Date?
    @State var isConfirmingDelete = false
    @State var oldOpenAIKey = OldOpenAIKey()
    @State var isConfirmingOldKeyDelete = false

    var body: some View {
        Form {
            if savedKey == nil {
                applySection
            } else {
                healthSection
            }
            Section {
                keyField
                verifyButton
                if let status {
                    statusRow(status)
                }
            }
            .listRowBackground(Token.Colors.rowBackground)
            if savedKey != nil {
                deleteSection
            }
            if oldOpenAIKey.isStored {
                oldOpenAIKeySection
            }
        }
        .scrollContentBackground(.hidden)
        .background(Token.Colors.groupedBackground)
        .navigationTitle("Claude 金鑰（API Key）")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // 切分頁再回來會再跑一次：貼到一半還沒存的金鑰不能被蓋掉。
            guard !hasLoaded else {
                return
            }
            hasLoaded = true
            loadKey()
            oldOpenAIKey.reload()
        }
    }

    /// 預設點點；眼睛按一下換成看得到的欄。兩個欄共用同一個字串，切換不會掉字。
    private var keyField: some View {
        HStack {
            Group {
                if isRevealed {
                    TextField("", text: $keyText, prompt: prompt)
                } else {
                    SecureField("", text: $keyText, prompt: prompt)
                }
            }
            .font(Token.Fonts.body)
            .foregroundStyle(Token.Colors.textPrimary)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)

            Button {
                isRevealed.toggle()
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .frame(width: Token.Shape.minTap, height: Token.Shape.minTap)
            }
            .buttonStyle(.borderless)
            .tint(Token.Colors.link)
            .accessibilityLabel(isRevealed ? "隱藏金鑰" : "顯示金鑰")
        }
    }

    /// placeholder 用 textSecondary，不用系統的 tertiaryLabel（使用規則第 6 條）。
    private var prompt: Text {
        Text("貼上金鑰").foregroundStyle(Token.Colors.textSecondary)
    }

    private var verifyButton: some View {
        Button {
            Task { await saveAndVerify() }
        } label: {
            Text(isVerifying ? "驗證中…" : "儲存並驗證")
                .font(Token.Fonts.body)
        }
        .tint(Token.Colors.link)
        .disabled(isVerifying)
    }

    /// 圖示＋文字一起出現，顏色不單獨承載意義（使用規則第 4 條）。
    private func statusRow(_ status: SettingsView.KeyStatus) -> some View {
        let symbol = status.isGood ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
        return HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
            Image(systemName: symbol)
                .foregroundStyle(status.isGood ? Token.Colors.link : Token.Colors.danger)
                .accessibilityHidden(true)
            Text(status.message)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    @MainActor
    private func loadKey() {
        do {
            let stored = try keyStore.read() ?? ""
            keyText = stored
            let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
            savedKey = trimmed.isEmpty ? nil : trimmed
        } catch {
            status = .loadFailed
        }
        reloadHealth()
    }

    @MainActor
    private func reloadHealth() {
        health = keyHealth.status(hasKey: savedKey != nil)
        lastSucceededAt = keyHealth.lastSucceededAt
    }

    /// 先存再驗：沒網路也不白貼（PRD「沒網路也能錄」）。存失敗就不驗，不讓人以為存好了。
    /// U3b：換了一把新的就先清掉舊的紀錄，再照這次驗的結果記。
    @MainActor
    private func saveAndVerify() async {
        // 按鈕變灰之前的那一瞬間再點一下也不送第二次。
        guard !isVerifying else {
            return
        }
        let trimmedKey = keyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            status = .empty
            return
        }
        isVerifying = true
        defer { isVerifying = false }

        do {
            try keyStore.save(trimmedKey)
        } catch {
            status = .saveFailed
            return
        }
        keyText = trimmedKey
        if trimmedKey != savedKey {
            keyHealth.reset()
        }
        savedKey = trimmedKey
        // 頂上那列馬上換成這把的狀態，不留著「沒金鑰」那時的值。
        reloadHealth()

        do {
            try await ClaudeClient().verifyAPIKey()
            keyHealth.recordVerified()
            status = .usable
        } catch let failure as OpenAIClient.Failure {
            keyHealth.record(failure)
            status = SettingsView.KeyStatus(verifyFailure: failure)
        } catch {
            // 剛存好卻讀不回來（APIKeyStore.Failure）：當讀取失敗講，不假裝驗過。
            status = .loadFailed
        }
        reloadHealth()
    }

    @MainActor
    func deleteKey() {
        do {
            try keyStore.delete()
            keyText = ""
            savedKey = nil
            status = nil
            keyHealth.reset()
            reloadHealth()
        } catch {
            status = .deleteFailed
        }
    }
}
