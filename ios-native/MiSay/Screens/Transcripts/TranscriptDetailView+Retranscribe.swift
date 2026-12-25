import SwiftUI

/// S2-5「從錄音重新轉錄」在詳情頁的這一半（2026-12-20 從 `+Editing` 搬出來）。
/// 有文字稿的篇，流水要新的口語稿和文字稿都好了才換（`TranscriptionQueue+Retranscribe`）；沒成功就講一聲，稿子沒動。
extension TranscriptDetailView {
    static let retranscribeNeedsConsentNote = "沒有重新轉錄，文字稿沒動。"
        + "重轉之後要送給 Claude 整理，這件事你還沒同意。"
    static let retranscribeNeedsKeyNote = "沒有重新轉錄，文字稿沒動。"
        + "重轉之後要送給 Claude 整理，先到設定貼上金鑰。"
    static let retranscribeCombinedNote = "沒有重新轉錄，這篇沒動。"
        + "剛才補錄的那段已經接進來了，重轉只轉得到第一段錄音，補錄的字會不見。"
    static let retranscribeFailedNote = "沒有換成新的，口語稿和文字稿都沒動。"

    /// 「⋯ → 錄音與原稿」收好才叫：兩張頁疊著，問同意的那張升不起來。
    func sourceClosed() {
        guard retranscribesAfterSource else {
            return
        }
        retranscribesAfterSource = false
        retranscribe()
    }

    /// 確認框按了重新轉錄才會叫。有文字稿的篇先問同意：沒同意就整理不出新的文字稿，
    /// 流水不會換，白轉一次。多久以前的篇都一樣問。
    private func retranscribe() {
        guard transcript.draftText != nil, AIConsentRequest.isNeeded else {
            startRetranscribe()
            return
        }
        consentRequest = AIConsentRequest(
            transcriptID: transcript.id,
            onRefuse: { repolishFailure = Self.retranscribeNeedsConsentNote },
            onAgree: startRetranscribe
        )
    }

    private func startRetranscribe() {
        flushAutosave()
        isEditing = false
        let source = transcript
        runPolish({ await queue.retranscribe(source) }, then: applyRetranscribe)
    }

    /// 有文字稿的篇沒成功：存檔沒動，畫面也不換，用要按「好」才收的框講原因。
    /// 底下那行的「再試一次」是給還沒有文字稿的篇用的，這裡按了不會動。
    /// 接過補錄的，沒有文字稿也用框講：再試幾次都不會重轉。
    private func applyRetranscribe(_ outcome: TranscriptionQueue.Outcome?) {
        let explains = transcript.draftText != nil || outcome == .alreadyCombined
        guard explains, let message = Self.retranscribeFailure(outcome) else {
            apply(outcome)
            return
        }
        repolishFailure = message
        if case let .outOfAllowance(_, shortage) = outcome {
            noteShortage(shortage)
        }
    }

    /// 成功、被取消回 nil。沒有金鑰時不會先問同意，流水一樣擋下來；轉到一半、整理到一半收回同意的也是。
    /// 走芋音伺服器用不到 Claude 金鑰：會走到這裡是收回又同意了，叫他再試一次。
    static func retranscribeFailure(
        _ outcome: TranscriptionQueue.Outcome?,
        route: AIRoute = AIRoute.stored()
    ) -> String? {
        switch outcome {
        case nil, .finished:
            nil
        case .awaitingConsent where AIConsentRequest.isNeeded(on: route):
            retranscribeNeedsConsentNote
        case .awaitingConsent where route == .ownKey:
            retranscribeNeedsKeyNote
        case .alreadyCombined:
            retranscribeCombinedNote
        case let .outOfAllowance(_, shortage):
            retranscribeFailedNote + shortageMessage(shortage)
        case let .polishFailed(_, failure):
            retranscribeFailedNote + rewriteFailureMessage(failure)
        case let .onDeviceTranscriptionFailed(failure):
            retranscribeFailedNote + RecordingResultView.reason(for: failure)
        default:
            retranscribeFailedNote + "等一下再試一次。"
        }
    }
}
