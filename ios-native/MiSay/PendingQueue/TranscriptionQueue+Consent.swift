import Foundation

/// 同意把文字送給 Claude 之前之後，流水這邊要記的事（2026-12-20）。真正擋請求的是 `ClaudeClient.send`。
extension TranscriptionQueue {
    /// 畫面自己跳出來問之前叫，回 true 才問。還沒問過的人、同一篇、這次打開 App 只問一次；
    /// 說過「先不要」的不再跳。使用者自己按 AI 功能的不走這裡，每次都問。
    func takeConsentOffer(for id: UUID) -> Bool {
        guard canOfferConsent(for: id) else {
            return false
        }
        return offeredConsent.insert(id).inserted
    }

    /// 只看該不該問，不記。詳情頁要等推頁的動畫跑完才升得起來，真的升起了才記進 `offeredConsent`。
    func canOfferConsent(for id: UUID) -> Bool {
        AIConsent.stored() == .notAsked && AIConsentRequest.isNeeded
            && !offeredConsent.contains(id)
    }

    /// 等動畫的時候離開了那一頁，就不問。`token` 認是哪一頁（`OpenEditor`）。
    func canOfferConsent(for id: UUID, onPage token: UUID) -> Bool {
        isEditorOpen(token: token, for: id) && canOfferConsent(for: id)
    }

    /// 使用者對著這一篇按了要整理：記下來，做到一半 App 被關掉，下次會接著做這一篇。
    /// 他自己按了取消就把記錄拿掉：不然回到前景又會自動送、再扣一次款。
    func polishOnRequest(_ transcript: Transcript) async -> Outcome? {
        defer {
            if Task.isCancelled {
                settings.uncoverAIConsent(transcript.id)
            }
        }
        guard !Task.isCancelled else {
            return nil
        }
        settings.coverWithAIConsent(transcript.id)
        return await retryPolish(transcript)
    }

    /// 剛轉好的那篇：同意了就整理；沒同意的也要通知字轉好了，講的是口語稿。
    func polishOrNotifyRaw(_ transcript: Transcript) async -> Outcome {
        let outcome = await polishAndSave(transcript)
        if case let .awaitingConsent(kept) = outcome {
            postReadyNotice(for: kept, isPolished: false)
        }
        return outcome
    }

    /// 自動續做輪不輪得到這一篇。同意之前錄的不自動送；使用者點名過的當成同意那一刻錄的，一樣只續做一天。
    func canResumePolish(_ transcript: Transcript, since cutoff: Date) -> Bool {
        let consentedAt = settings.aiConsentGrantedAt ?? .distantPast
        if settings.isCoveredByAIConsent(transcript.id) {
            let start = consentedAt >= cutoff ? Date.distantPast : cutoff
            return Self.needsPolishResume(transcript, since: start)
        }
        return transcript.createdAt >= consentedAt
            && Self.needsPolishResume(transcript, since: cutoff)
    }

    /// 有文字稿的篇，重轉要連新的文字稿都整理好才換（`+Retranscribe`）；沒同意就整理不出來，不用白轉。
    /// 還沒有文字稿的篇只換口語稿，照常重轉。
    func cannotReplaceDraft(_ transcript: Transcript) -> Bool {
        hasDraft(transcript) && AIConsent.stored() != .granted
    }

    /// 照存檔裡最新的看；一時讀不到就照手上的。
    func hasDraft(_ transcript: Transcript) -> Bool {
        let current = (try? latest(of: transcript)) ?? transcript
        return current.draftText != nil
    }
}
