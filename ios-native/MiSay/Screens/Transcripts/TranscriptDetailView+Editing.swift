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

    /// 「整理這篇」：只有還沒有文字稿的篇會出現，所以直接存回同一篇。
    /// 走整理流水的分塊潤飾（S2-3）：長稿不會一次送整篇超時；做到一半失敗，下次從下一塊接著做。
    func polishThis() {
        guard transcript.draftText == nil else {
            return
        }
        // 這次已經為這篇問過：滑掉之後再打開，不再自己跳出來。
        queue.offeredConsent.insert(transcript.id)
        AIConsentRequest.ask(in: $consentRequest, for: transcript.id) {
            let source = transcript
            runPolish { await queue.polishOnRequest(source) }
        }
    }

    /// 從捷徑、控制中心錄的，或在背景轉好的，那時沒有畫面可以問：打開這篇時問一次。
    /// 只問本來就會自動整理的那幾篇；說過「先不要」的、這次用的時候為這篇問過的都不問。等推頁的動畫跑完，太早升起來會沒反應。
    func offerConsentIfWaiting() {
        let window = TranscriptionQueue.resumePolishWithinSeconds
        let cutoff = Date().addingTimeInterval(-window)
        guard !queue.inFlight.contains(transcript.id.uuidString),
              TranscriptionQueue.needsPolishResume(transcript, since: cutoff),
              queue.takeConsentOffer(for: transcript.id)
        else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Self.focusDelayMilliseconds))
            polishThis()
        }
    }

    static let retranscribeNeedsConsentNote = "沒有重新轉錄，文字稿沒動。"
        + "重轉之後要送給 Claude 整理，這件事你還沒同意。"
    static let retranscribeNeedsKeyNote = "沒有重新轉錄，文字稿沒動。"
        + "重轉之後要送給 Claude 整理，先到設定貼上金鑰。"

    /// 「⋯ → 錄音與原稿」收好才叫：兩張頁疊著，問同意的那張升不起來。
    func sourceClosed() {
        guard retranscribesAfterSource else {
            return
        }
        retranscribesAfterSource = false
        retranscribe()
    }

    /// S2-5「從錄音重新轉錄」：確認框按了重新轉錄才會叫。
    /// 有文字稿的篇先問同意：沒同意就重轉，舊的會不見、新的又整理不出來。多久以前的篇都一樣問。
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

    /// 沒有金鑰時不會問同意，流水一樣擋下來；轉到一半收回同意的也是。
    private func applyRetranscribe(_ outcome: TranscriptionQueue.Outcome?) {
        guard case let .awaitingConsent(kept) = outcome, kept.draftText != nil else {
            apply(outcome)
            return
        }
        repolishFailure = AIConsentRequest.isNeeded
            ? Self.retranscribeNeedsConsentNote
            : Self.retranscribeNeedsKeyNote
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

    /// `finish` 沒給就照整理、重新轉錄的結局處理（`apply`）。
    private func runPolish(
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

    private func apply(_ outcome: TranscriptionQueue.Outcome?) {
        switch outcome {
        case let .finished(updated):
            transcript = updated
            draftEdit = updated.draftText ?? ""
            recapPolish(of: updated)
        case let .polishFailed(updated, _), let .draftNotSaved(updated):
            showLatest(of: updated)
            polishFailed = true
        case let .awaitingConsent(kept):
            showLatest(of: kept)
            offerConsentIfWaiting()
        case nil:
            break
        case .noAPIKey, .transcriptionFailed, .onDeviceTranscriptionFailed, .storageFailed,
             .recordingUnreadable, .progressUnreadable, .recordingNotDeleted:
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

    func cancelPolish() {
        polishTask?.cancel()
        polishTask = nil
        isPolishing = false
    }
}
