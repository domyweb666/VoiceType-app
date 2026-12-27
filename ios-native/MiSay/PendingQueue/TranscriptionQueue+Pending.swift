import Foundation

/// 自動續轉（片 D5、S2-4）：首頁出現、回到前景時叫。先把留下的錄音一筆一筆做完
/// （還沒決定的、丟掉的不碰），
/// 再補潤飾沒做完的篇（停止後鎖屏、斷網、App 被殺都可能停在潤飾中間）。
extension TranscriptionQueue {
    /// 只補這麼近的篇：更早的沒有文字稿，多半是潤飾一直失敗、使用者自己決定放著，
    /// 每次回到前景都重送會一直花錢。詳情頁有「整理這篇」可以手動補。
    static let resumePolishWithinSeconds: TimeInterval = 24 * 60 * 60
    /// 在背景待超過這麼久，系統多半已經把 App 暫停過：手上的請求可能卡著等到 180 秒超時才放棄，
    /// 回到前景時直接取消重送（S2-7）。做好的段與塊都存了，重送只送手上那一段。
    static let stuckAfterBackgroundSeconds: TimeInterval = 30

    /// 首頁出現時叫。不用畫面自己的 .task：推頁時首頁會消失、.task 被取消，整理到一半的那筆會被當成失敗。
    /// 錄音面板開著（或正要打開）就先記著，收起來再跑：面板剛留下的那段要由面板自己整理，
    /// 被續轉搶走的話看不到進度、不會複製，也問不到同意。
    func startPendingRun(isPanelOpening: Bool = false) {
        guard !isPanelOpening, openPanels.isEmpty else {
            runsWhenPanelsClose = true
            return
        }
        launchPendingRun(after: nil)
    }

    func panelOpened(_ id: UUID) {
        openPanels.insert(id)
    }

    func panelClosed(_ id: UUID) {
        openPanels.remove(id)
        guard openPanels.isEmpty, runsWhenPanelsClose else {
            return
        }
        runsWhenPanelsClose = false
        launchPendingRun(after: nil)
    }

    func noteBackgrounded() {
        lastBackgroundedAt = Date()
    }

    func returnedToForeground() {
        defer { lastBackgroundedAt = nil }
        guard isProcessingPending,
              let backgroundedAt = lastBackgroundedAt,
              Date().timeIntervalSince(backgroundedAt) >= Self.stuckAfterBackgroundSeconds
        else {
            startPendingRun()
            return
        }
        DiagnosticLog.shared.record("回到前景，取消卡住的整理重送")
        let stuck = pendingRun
        stuck?.cancel()
        launchPendingRun(after: stuck)
    }

    /// 上一輪被取消時先等它收完，新的一輪才開始；不然兩輪交錯，「失敗就停」就不準了。
    private func launchPendingRun(after previous: Task<Void, Never>?) {
        // 正在跑的那一輪要留著它的 Task：之後回到前景要取消的是它，不是一個馬上就結束的新 Task。
        if previous == nil, isProcessingPending {
            return
        }
        pendingRun = Task { [weak self] in
            await previous?.value
            await self?.runUnlessPanelOpen()
        }
    }

    /// 等上一輪收完的時候面板可能剛打開，真的要跑之前再看一次。
    private func runUnlessPanelOpen() async {
        guard openPanels.isEmpty else {
            runsWhenPanelsClose = true
            return
        }
        await processPending()
    }

    /// 自動續轉：從最舊的開始，一筆一筆；哪一筆失敗就停，等下次條件齊了再來。
    /// 進度一時讀不到的只跳過那一筆：不擋後面的，下一輪再試。
    func processPending() async {
        // 首頁出現、回到前景都會叫；同一時間只跑一輪，不然兩輪會交錯、「失敗就停」就不準了。
        guard !isProcessingPending, let recordings = try? pending.shelves().kept else {
            return
        }
        isProcessingPending = true
        defer { isProcessingPending = false }
        let loaded = try? store.loadAll()
        if let loaded {
            await tidyRetainedRecordings(of: loaded)
        }
        retryWaitingAppends()
        // 這輪真的整理了錄音，存檔裡就多了新的篇，補潤飾要重讀；沒有的話用開頭讀到的就好（性能檢查 H2）。
        var processedAny = false
        for recording in recordings.reversed() {
            guard !Task.isCancelled else {
                return
            }
            // 清單是開跑時拍的照：這段時間面板可能已經整理完那一筆、錄音檔已刪。
            let exists = FileManager.default.fileExists(atPath: recording.url.path)
            guard exists, !refusedRecordings.contains(recording.id) else {
                continue
            }
            processedAny = true
            let outcome = await process(recordingAt: recording.url)
            switch outcome {
            case let .awaitingConsent(kept):
                // 自動續轉沒有畫面可以問：補錄的那段先用口語稿接回原篇。
                _ = mergeIntoAppendTarget(kept)
            case .finished, .polishFailed, .outOfAllowance, .draftNotSaved, .progressUnreadable,
                 .alreadyCombined, .notKept, nil:
                continue
            case .transcriptionFailed(.rejected), .recordingUnreadable:
                refusedRecordings.insert(recording.id)
            case .noAPIKey, .transcriptionFailed, .onDeviceTranscriptionFailed, .storageFailed,
                 .recordingNotDeleted:
                return
            }
        }
        await resumeUnfinishedPolishing(loaded: processedAny ? nil : loaded)
    }

    /// 到期的留存錄音清掉；設了一直留著就改成壓小。
    private func tidyRetainedRecordings(of loaded: TranscriptStore.LoadResult) async {
        let keepsForever = settings.keepsRecordingsForever
        retained.purge(
            loaded: loaded,
            excluding: inFlight,
            keepsForever: keepsForever,
            declinedAt: settings.aiConsentDeclinedAt
        )
        if keepsForever {
            await compressKeptRecordings(of: loaded.transcripts)
        }
    }

    /// K4：有文字稿的留存 WAV 一篇一篇壓成 m4a。正在用的篇（重轉、潤飾）跳過；
    /// 壓的時候自己也算在用，別人不會同時動它。壓一小時的錄音要好幾秒，不佔畫面那條線。
    private func compressKeptRecordings(of transcripts: [Transcript]) async {
        let ids = transcripts.filter { $0.draftText != nil }.flatMap {
            [$0.id] + ($0.mergedRecordings ?? []).map(\.id)
        }
        for id in ids {
            let key = id.uuidString
            guard !inFlight.contains(key), let wav = try? retained.url(for: id),
                  FileManager.default.fileExists(atPath: wav.path)
            else {
                continue
            }
            inFlight.insert(key)
            let retained = retained
            await Task.detached(priority: .utility) {
                retained.compressKept(id)
            }.value
            finishInFlight(key)
        }
    }

    /// S2-8 待轉錄單筆「整理這一個」：被標紅的也再試一次（換了金鑰之後用得到），還是被拒就再標回去。
    func processOne(recordingAt url: URL) async -> Outcome? {
        let name = url.lastPathComponent
        refusedRecordings.remove(name)
        let outcome = await process(recordingAt: url)
        switch outcome {
        case .transcriptionFailed(.rejected), .recordingUnreadable:
            refusedRecordings.insert(name)
        default:
            break
        }
        return outcome
    }

    /// 從最舊的開始補；哪一篇失敗就停（跟錄音同一條規矩），下次回到前景再來。
    /// `loaded` 是這輪開頭讀到的；nil 就重讀。候選篇輪到時還會各自再讀一次最新的，所以舊一點也不會送錯。
    private func resumeUnfinishedPolishing(loaded earlier: TranscriptStore.LoadResult?) async {
        guard AIConsent.stored() == .granted,
              let loaded = earlier ?? (try? store.loadAll())
        else {
            return
        }
        let cutoff = Date().addingTimeInterval(-Self.resumePolishWithinSeconds)
        let candidates = loaded.transcripts.reversed().filter {
            canResumePolish($0, since: cutoff)
        }
        for candidate in candidates {
            // 面板或詳情頁正在潤飾這篇：不重送，同一篇不同時花兩次錢。
            // 輪到它之前可能接過錄音、整理過、刪掉了：照存檔裡最新的再判一次。
            guard !inFlight.contains(candidate.id.uuidString),
                  let transcript = try? store.load(id: candidate.id),
                  canResumePolish(transcript, since: cutoff)
            else {
                continue
            }
            guard case .finished = await retryPolish(transcript) else {
                return
            }
        }
    }

    /// 還沒有文字稿、口語稿不是空的、而且是做到一半的（有做好的塊）或是最近一天的。
    /// 額度不夠、被伺服器拒絕而停下的不自動再送，等使用者按。
    static func needsPolishResume(_ transcript: Transcript, since cutoff: Date) -> Bool {
        guard transcript.draftText == nil, transcript.tidyRound?.stoppedAt == nil,
              !transcript.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return false
        }
        return transcript.polishedChunks != nil || transcript.createdAt >= cutoff
    }
}
