import SwiftUI

/// 沒整理好的結局（B 版沒畫，照 B 的排法放）：上半部講錄音在哪、原因放狀態條；鈕在托盤。
/// 2026-11-27 從主檔搬出來，讓它留在 300 行內。
extension RecordingResultView {
    /// `lead` 講錄音還在不在、有沒有扣款；原因用狀態條。潤飾失敗那幾種沒有 `lead`，一句話就講完，
    /// 首頁的弧線上面不能空著，放失敗的圖示。
    @ViewBuilder
    func failedLead(_ lead: String?) -> some View {
        if let lead {
            Text(lead)
                .font(Token.Fonts.sectionTitle)
                .foregroundStyle(Token.Colors.textPrimary)
        } else if horizon != nil {
            IconCircle.failure
        }
        gapLine
    }

    func failedReason(_ reason: String) -> some View {
        StatusStrip(glyph: .failed, message: reason)
    }

    /// 只有 OpenAI 轉錄會走到這裡，現在沒有畫面選得到它。
    var noAPIKeyTray: some View {
        Button("完成") { close() }
            .buttonStyle(TextButtonStyle())
    }

    @ViewBuilder
    var retryTray: some View {
        Button("重試") { process() }
            .buttonStyle(PrimaryButtonStyle())
        Button("完成") { close() }
            .buttonStyle(TextButtonStyle())
    }

    @ViewBuilder
    func polishFailedTray(_ transcript: Transcript) -> some View {
        Button("再試一次") { retryPolish(transcript) }
            .buttonStyle(PrimaryButtonStyle())
        if returningTo == nil {
            Button("打開這篇") { onOpenTranscript(transcript) }
                .buttonStyle(TextButtonStyle())
        }
        Button("完成") { close() }
            .buttonStyle(TextButtonStyle())
    }

    /// 不刪的話下一輪會再整理一次這段錄音，所以叫使用者自己去待轉錄刪。
    @ViewBuilder
    func recordingNotDeletedTray(_ transcript: Transcript) -> some View {
        if returningTo == nil {
            Button("打開這篇") { onOpenTranscript(transcript) }
                .buttonStyle(PrimaryButtonStyle())
        }
        Button("完成") { close() }
            .buttonStyle(TextButtonStyle())
    }
}
