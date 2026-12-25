import SwiftUI

/// 金鑰頁改版第 3 項（U3c）多出來的三塊：沒金鑰時的「去 Anthropic 拿金鑰」、存過時頂上的狀態、卡外的刪除。
/// 拆出來讓 `APIKeySettingsView.swift` 的型別本體留在 200 行內。
extension APIKeySettingsView {
    /// 首次體驗檔第一節：金鑰欄旁要有「去申請」。網址是 Anthropic（Claude API）主控台的金鑰頁。
    static let applyURL = URL(string: "https://console.anthropic.com/settings/keys")
    static let deleteNote = "之後錄完一樣先問你要不要留。留下的會轉成文字，只是不會潤飾。"

    /// 沒金鑰時第一列整列可點，取代原本卡片外那行小字連結（I05）。
    @ViewBuilder
    var applySection: some View {
        if let url = Self.applyURL {
            Section {
                Link(destination: url) {
                    HStack {
                        Text("去 Anthropic 拿金鑰")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .accessibilityHidden(true)
                    }
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.link)
                    .contentShape(Rectangle())
                }
            }
            .listRowBackground(Token.Colors.rowBackground)
        }
    }

    /// 存過金鑰時頂上先講能不能用（R23）；有整理成功的紀錄才寫時間。
    var healthSection: some View {
        Section {
            HStack(spacing: Token.Space.s) {
                Image(systemName: healthSymbol)
                    .foregroundStyle(healthTint)
                    .accessibilityHidden(true)
                Text(health.title)
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.textPrimary)
            }
            .accessibilityElement(children: .combine)
        } footer: {
            if let lastSucceededAt {
                Text(Self.lastSucceededText(lastSucceededAt))
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    /// 可以用是深金勾；不能用、額度用完是紅色驚嘆號，跟設定第一層那列同一套。
    private var healthSymbol: String {
        health.needsAttention ? "exclamationmark.circle.fill" : "checkmark.circle.fill"
    }

    private var healthTint: Color {
        health.needsAttention ? Token.Colors.danger : Token.Colors.link
    }

    /// 刪了要回 Anthropic 主控台重開一把（I66），所以自己一張卡、按了先問一次。
    var deleteSection: some View {
        Section {
            Button("刪除金鑰", role: .destructive) {
                isConfirmingDelete = true
            }
            .font(Token.Fonts.body)
            .tint(Token.Colors.danger)
            .confirmationDialog(
                "刪除金鑰？",
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible
            ) {
                Button("刪除金鑰", role: .destructive) { deleteKey() }
                Button("取消", role: .cancel) {}
            } message: {
                Text(Self.deleteNote)
            }
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    /// 舊版留下的 OpenAI 金鑰，真的存著才出現，刪完就消失。
    var oldOpenAIKeySection: some View {
        Section {
            Button("刪除以前的 OpenAI 金鑰", role: .destructive) {
                isConfirmingOldKeyDelete = true
            }
            .font(Token.Fonts.body)
            .tint(Token.Colors.danger)
            .confirmationDialog(
                "刪除以前的 OpenAI 金鑰？",
                isPresented: $isConfirmingOldKeyDelete,
                titleVisibility: .visible
            ) {
                Button("刪除金鑰", role: .destructive) { oldOpenAIKey.delete() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("只刪掉這支手機上存的。要讓這把金鑰失效，到 OpenAI 後台撤銷。")
            }
        } footer: {
            if oldOpenAIKey.deleteFailed {
                Text("沒刪掉，金鑰還在這支手機上。再按一次試試。")
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.danger)
            } else {
                Text("舊版留下的，芋音現在用不到。")
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
        }
        .listRowBackground(Token.Colors.rowBackground)
    }

    /// 「上次整理成功：今天 11:33」。日子照文字稿清單右上角的寫法（今天、週二、11/17），後面接時間。
    static func lastSucceededText(
        _ date: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let group = TranscriptListView.groupTitle(for: date, now: now, calendar: calendar)
        let day = group == TranscriptListView.todayTitle
            ? group
            : TranscriptListView.rowDate(for: date, group: group, now: now, calendar: calendar)
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
        return "上次整理成功：\(day) \(date.formatted(style.hour().minute()))"
    }
}
