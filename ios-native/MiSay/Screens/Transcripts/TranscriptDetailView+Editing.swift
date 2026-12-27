import SwiftUI

/// E2 改字自動存、整理這篇、複製。2026-11-07 從詳情檔搬出來，讓它留在 300 行內。
/// 2026-11-08 米：重新潤飾拿掉（會蓋掉改好的字）；整理只給還沒有文字稿的那篇，沒有東西會被蓋。
extension TranscriptDetailView {
    func copy() {
        guard !currentText.isEmpty else {
            return
        }
        DraftPasteboard.copy(currentText)
        copyCount += 1
        showsCopied = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            showsCopied = false
        }
    }

    func scheduleAutosave() {
        // 整理中（含從錄音重新轉錄）不存：會拿舊的那份蓋掉流水剛存的新口語稿。
        guard !isPolishing, transcript.draftText != nil, draftEdit != transcript.draftText else {
            return
        }
        autosaveTask?.cancel()
        autosaveTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.autosaveDelaySeconds))
            guard !Task.isCancelled else {
                return
            }
            flushAutosave()
        }
    }

    /// 存不進去只能大聲：用狀態條講。畫面上的字不會丟（還在編輯框裡）。
    /// 只動 `draftText`，`originalDraft` 留著給之後比對「改了哪裡」。
    func flushAutosave() {
        autosaveTask?.cancel()
        autosaveTask = nil
        guard transcript.draftText != nil, draftEdit != transcript.draftText else {
            return
        }
        do {
            try saveDraftEdit()
            saveFailed = false
        } catch {
            polishFailed = false
            saveFailed = true
        }
    }

    /// 照存檔裡最新的那份改：標題、補錄、學到哪都可能是別人剛寫的，手上的不蓋過去。
    /// 已經在垃圾桶的不存，免得又回到清單；存檔裡找不到（壞檔被搬走）就存手上的，不掉字。
    /// 但這頁開著時刪過全部資料就不存：存手上的會讓刪掉的那篇跑回來。
    private func saveDraftEdit() throws {
        undoDiscard()
        let store = TranscriptStore()
        let stored = try store.load(id: transcript.id)
        let isInTrash = try stored == nil && store.trashedIDs().contains(transcript.id)
        guard !isInTrash else {
            throw RewriteFailure.transcriptGone
        }
        var updated = stored ?? transcript
        // 離開這頁之後才送來的字：存檔可能已經被流水接過錄音，那份先留一版，不會少字。
        let wasReplaced = updated.draftText != transcript.draftText
        // 新文稿寫過又全刪也留一版：離開時整篇進垃圾桶，撿得回剛寫的字。
        let isClearing = openedBlank && Transcript.isBlank(draftEdit)
        // 這次打開第一次存、或連著改超過十分鐘：先把存檔裡那份（改之前的樣子）留一版。
        let keepsVersion = isVersionDue || wasReplaced || isClearing
        if keepsVersion {
            updated.keepVersion()
        }
        updated.startGrowth()
        updated.draftText = draftEdit
        updated.lastEditPoint = editPoint
        updated.recordGrowth(isEdit: true)
        updated.updatedAt = Date()
        try store.save(updated, openedInGeneration: openedEraseGeneration)
        transcript = updated
        if keepsVersion {
            markVersionKept()
        }
    }

    /// 「整理這篇」：還沒有文字稿的篇，或額度用完只整理好前段的篇（`+Untidied`），存回同一篇。
    /// 走整理流水的分塊潤飾（S2-3）：長稿不會一次送整篇超時；做到一半失敗，下次從下一塊接著做。
    func polishThis() {
        guard transcript.draftText == nil || transcript.isPartlyTidied else {
            // 沒整理成之後，後面那段被手改過：沒有東西可以再試，那條收掉。
            polishFailed = false
            return
        }
        guard AIConsentRequest.isNeeded else {
            startPolish()
            return
        }
        let id = transcript.id
        consentRequest = AIConsentRequest(
            transcriptID: id,
            // 真的升起來才算為這篇問過：滑掉之後再打開，不再自己跳出來。
            onShow: { queue.offeredConsent.insert(id) },
            onAgree: startPolish
        )
    }

    private func startPolish() {
        guard transcript.draftText == nil else {
            continueTidying()
            return
        }
        let source = transcript
        runPolish { await queue.polishOnRequest(source) }
    }

    /// 從捷徑、控制中心錄的，或在背景轉好的，那時沒有畫面可以問：打開這篇時問一次。
    /// 只問本來就會自動整理的那幾篇；說過「先不要」的、這次用的時候為這篇問過的都不問。等推頁的動畫跑完，太早升起來會沒反應。
    /// 等的時候離開了這頁就不問、也不記，下次打開再問。
    func offerConsentIfWaiting() {
        let window = TranscriptionQueue.resumePolishWithinSeconds
        let cutoff = Date().addingTimeInterval(-window)
        guard !queue.inFlight.contains(transcript.id.uuidString),
              TranscriptionQueue.needsPolishResume(transcript, since: cutoff),
              queue.canOfferConsent(for: transcript.id)
        else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Self.focusDelayMilliseconds))
            guard consentRequest == nil, !queue.inFlight.contains(transcript.id.uuidString),
                  queue.canOfferConsent(for: transcript.id, onPage: editorToken)
            else {
                return
            }
            polishThis()
        }
    }

    /// 2026-12-09 米：當初用保留原聲整理的篇，用改得更多的那一種再整理一次（`+Repolish`）。確認框按了才會叫。
    /// 送的是存好的那份文字稿，所以先存；存不進去就不送（狀態條已經講了）。
    func repolish() {
        flushAutosave()
        guard !hasUnsavedDraft else {
            return
        }
        isEditing = false
        // 這次手改對的詞先記下來：整理完「上次看到哪」會換成新的那份，沒記的之後比不到。
        CorrectedWordsRunner.start(only: transcript.id)
        let source = transcript
        runPolish({ await queue.repolish(source) }, then: applyRepolish)
    }

    /// `finish` 沒給就照整理的結局處理（`apply`）。
    func runPolish(
        _ work: @escaping @MainActor () async -> TranscriptionQueue.Outcome?,
        then finish: (@MainActor (TranscriptionQueue.Outcome?) -> Void)? = nil
    ) {
        polishFailed = false
        isPolishing = true
        polishTask = Task { @MainActor in
            let outcome = await work()
            isPolishing = false
            // 使用者自己按取消，不跳訊息（詞彙表語氣規則）；做好的塊流水已經存了。
            guard !Task.isCancelled else {
                return
            }
            if let finish {
                finish(outcome)
            } else {
                apply(outcome)
            }
            queue.mergeWaiting(into: transcript.id)
        }
    }

    func apply(_ outcome: TranscriptionQueue.Outcome?) {
        switch outcome {
        case let .finished(updated):
            transcript = updated
            draftEdit = updated.draftText ?? ""
            recapPolish(of: updated)
        case let .polishFailed(updated, failure):
            showLatest(of: updated)
            notePolishFailure(failure)
        case let .draftNotSaved(updated):
            showLatest(of: updated)
            polishFailed = true
        case let .outOfAllowance(updated, shortage):
            showLatest(of: updated)
            repolishFailure = Self.shortageMessage(shortage)
            noteShortage(shortage)
        case let .awaitingConsent(kept):
            showLatest(of: kept)
            offerConsentIfWaiting()
        case nil:
            break
        case .noAPIKey, .transcriptionFailed, .onDeviceTranscriptionFailed, .storageFailed,
             .recordingUnreadable, .progressUnreadable, .recordingNotDeleted, .alreadyCombined,
             .notKept:
            polishFailed = true
        }
    }

    /// 整理的時候可能取了標題：流水手上那份是開始時的，換成存檔裡最新的。一時讀不到就不換。
    private func showLatest(of updated: Transcript) {
        if let latest = try? queue.latest(of: updated) {
            transcript = latest
            draftEdit = latest.draftText ?? draftEdit
        }
    }

    /// 同意前錄的舊篇是點名才整理的：取消就拿掉記錄，回到前景才不會又自動送、又扣款。
    func cancelPolish() {
        queue.settings.uncoverAIConsent(transcript.id)
        polishTask?.cancel()
        polishTask = nil
        isPolishing = false
    }
}
