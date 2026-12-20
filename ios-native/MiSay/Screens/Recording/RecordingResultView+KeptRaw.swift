import SwiftUI

/// 沒同意把文字送給 Claude 的結局（2026-12-20）：口語稿存好就是做完，不當成失敗。
/// 還沒問過就在這時問：錄音停了、字也轉好了，下一步才要送。
extension RecordingResultView {
    static func keptRawMessage(isInEditor: Bool, isMerged: Bool, isWaiting: Bool) -> String {
        guard isInEditor else {
            return "這是剛轉好的口語稿，沒有送給 AI 整理。"
        }
        if isMerged {
            return "剛才錄的已經放回文稿裡，沒有送給 AI 整理。"
        }
        return isWaiting
            ? "沒有送給 AI 整理，口語稿等一下會放回文稿裡。"
            : "沒有送給 AI 整理，口語稿另外存成一篇，在文字稿清單裡。"
    }

    /// 說過「先不要」的不再問，等他自己按「用 AI 整理」。
    func keepRaw(_ transcript: Transcript) {
        status = .keptRaw(transcript)
        guard transcript.id != returningTo else {
            dismissIfReturned(transcript)
            return
        }
        if isShown, AppSettings.shared.aiConsent == .notAsked {
            askThenPolish(transcript)
        }
    }

    private func askThenPolish(_ transcript: Transcript) {
        guard AIConsentRequest.isNeeded else {
            retryPolish(transcript)
            return
        }
        consentRequest = AIConsentRequest(
            // 同意也算進剛錄好的這一篇；存檔只記到秒，往前讓一秒才對得上。
            coversFrom: transcript.createdAt.addingTimeInterval(-1),
            onDecline: { keepRaw(queue.mergeIntoAppendTarget(transcript)) },
            onAgree: { retryPolish(transcript) }
        )
    }

    func keptRawStage(_ transcript: Transcript) -> some View {
        Group {
            VStack(alignment: .leading, spacing: Token.Space.s) {
                HStack(spacing: Token.Space.s) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(Token.Fonts.icon)
                        .foregroundStyle(Token.Colors.accent)
                        .accessibilityHidden(true)
                    Text("口語稿存好了")
                        .font(titleFont)
                        .foregroundStyle(Token.Colors.textPrimary)
                }
                gapLine
            }
            previewCard(PlainTextExport.opening(of: transcript.displayText))
            message(Self.keptRawMessage(
                isInEditor: returningTo != nil,
                isMerged: transcript.id == returningTo,
                isWaiting: queue.isWaitingToAppend(transcript.id)
            ))
        }
    }

    @ViewBuilder
    func keptRawTray(_ transcript: Transcript) -> some View {
        if returningTo == nil {
            Button("打開這篇") { onOpenTranscript(transcript) }
                .buttonStyle(PrimaryButtonStyle())
        }
        if transcript.id != returningTo {
            Button("用 AI 整理") { askThenPolish(transcript) }
                .buttonStyle(TextButtonStyle())
        }
        Button("完成") { close() }
            .buttonStyle(TextButtonStyle())
    }
}
