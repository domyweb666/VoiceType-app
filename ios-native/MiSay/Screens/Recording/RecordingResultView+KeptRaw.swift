import SwiftUI

/// 沒同意把文字送給 Claude 的結局（2026-12-20）：口語稿存好就是做完，不當成失敗。
/// 還沒問過就在這時問：錄音停了、字也轉好了，下一步才要送。
extension RecordingResultView {
    static func keptRawMessage(isInEditor: Bool, isMerged: Bool, isWaiting: Bool) -> String {
        if isMerged {
            let subject = isInEditor ? "剛才錄的" : "這段"
            return "\(subject)已經放回文稿裡，沒有送給 AI 整理。"
        }
        if isWaiting {
            return "沒有送給 AI 整理，口語稿等一下會放回文稿裡。"
        }
        return isInEditor
            ? "沒有送給 AI 整理，口語稿另外存成一篇，在文字稿清單裡。"
            : "這是剛轉好的口語稿，沒有送給 AI 整理。"
    }

    /// 說過「先不要」的不再問，等他自己按「用 AI 整理」。面板收起來了就沒有畫面可以問。
    func keepRaw(_ transcript: Transcript) {
        guard isShown, queue.canOfferConsent(for: transcript.id) else {
            settleRaw(transcript)
            return
        }
        status = .keptRaw(transcript)
        askThenPolish(transcript)
    }

    /// 這次不整理：補錄的那段用口語稿接回原篇，不等以後。
    private func settleRaw(_ transcript: Transcript) {
        let kept = queue.mergeIntoAppendTarget(transcript)
        status = .keptRaw(kept)
        dismissIfReturned(kept)
    }

    /// 原篇在忙的時候會晚一點才接上，面板還開著，所以也看流水記的。
    /// 先放著、之後從錄音頁留下的補錄沒有 `returningTo`，只看流水記的：手上是那段自己，或已經是接好的原篇。
    private func isBackInDraft(_ transcript: Transcript) -> Bool {
        guard let returningTo else {
            return queue.mergedAppends[transcript.id] != nil
                || queue.mergedAppends.values.contains(transcript.id)
        }
        return transcript.id == returningTo || queue.mergedAppends[transcript.id] == returningTo
    }

    private func willGoBack(_ transcript: Transcript) -> Bool {
        queue.appendTargetsByTranscript[transcript.id] != nil
            || queue.isWaitingToAppend(transcript.id)
    }

    private func askThenPolish(_ transcript: Transcript) {
        guard AIConsentRequest.isNeeded else {
            retryPolish(transcript)
            return
        }
        consentRequest = AIConsentRequest(
            transcriptID: transcript.id,
            onRefuse: { settleRaw(transcript) },
            onShow: { queue.offeredConsent.insert(transcript.id) },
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
                isMerged: isBackInDraft(transcript),
                isWaiting: willGoBack(transcript)
            ))
        }
    }

    @ViewBuilder
    func keptRawTray(_ transcript: Transcript) -> some View {
        if returningTo == nil {
            Button("打開這篇") { onOpenTranscript(transcript) }
                .buttonStyle(PrimaryButtonStyle())
        }
        if !isBackInDraft(transcript) {
            Button("用 AI 整理") { askThenPolish(transcript) }
                .buttonStyle(TextButtonStyle())
        }
        Button("完成") { close() }
            .buttonStyle(TextButtonStyle())
    }
}
