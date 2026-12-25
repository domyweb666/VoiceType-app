import Foundation

/// 錄完先問要不要留（2026-12-25 米選做法 A）。留下之前，文字和聲音都不准送出手機。
/// 真正擋的地方是 `process`：待轉錄的錄音要送出去只有那一個入口，沒有「留下」的記號就停在門口。
/// 留下之前只做一件事：用 iPhone 內建的轉錄先把字轉出來給人看，聲音不離開手機。
extension TranscriptionQueue {
    /// 還沒決定的那段，字轉到哪了。
    enum PreviewState: Equatable {
        case transcribing(segment: Int, total: Int)
        case done
        case failed
        /// 設定選了 OpenAI 轉錄：聲音要送出去才轉得了，等留下再轉。
        case waitsForKeep
    }

    func isKept(_ url: URL) -> Bool {
        RecordingDecisions().choice(forRecordingAt: url) == .kept
    }

    // MARK: - 三顆鈕

    /// 「留下，開始整理」：只記下來，整理由叫的人接著叫 `process`。記不進去就丟錯，不送。
    func keep(recordingAt url: URL) throws {
        let decisions = RecordingDecisions()
        switch decisions.choice(forRecordingAt: url) {
        case .kept:
            return
        case .dropped:
            throw RecordingDecisions.Failure.wrongState
        case .undecided:
            try decisions.save(.kept, forRecordingAt: url)
        }
    }

    /// 「不要這段」：進垃圾桶。已經留下的可能正在整理，不給丟。
    func drop(recordingAt url: URL, now: Date = Date()) throws {
        let decisions = RecordingDecisions()
        guard decisions.choice(forRecordingAt: url) == .undecided else {
            throw RecordingDecisions.Failure.wrongState
        }
        try decisions.save(.dropped(at: now), forRecordingAt: url)
    }

    /// 「復原」、垃圾桶的「放回去」：都回到還沒決定。
    func restoreDropped(recordingAt url: URL) throws {
        let decisions = RecordingDecisions()
        guard case .dropped = decisions.choice(forRecordingAt: url) else {
            throw RecordingDecisions.Failure.wrongState
        }
        try decisions.save(.undecided, forRecordingAt: url)
    }

    /// 垃圾桶的「立刻刪除」與到期清除。還在轉字的先停下、等它收完：不等的話，它會在刪完之後又寫出一份字。
    func deleteDropped(recordingAt url: URL) async throws {
        let name = url.lastPathComponent
        await stopPreview(ofRecordingNamed: name)
        // 等的時候可能被放回去了，再看一次。
        guard case .dropped = RecordingDecisions().choice(forRecordingAt: url) else {
            throw RecordingDecisions.Failure.wrongState
        }
        try pending.deleteDropped(recordingAt: url)
        previews[name] = nil
        appendTargets[name] = nil
    }

    /// 待轉錄清單的「刪除這個錄音」。跟上面一樣，先等手機先轉的那一步停下來才刪。
    /// 正在等它的整理流水也會醒來，看到 `deletingRecordings` 就不往下走。
    func deletePending(_ recording: PendingRecordings.Recording) async throws {
        let name = recording.id
        deletingRecordings.insert(name)
        defer { deletingRecordings.remove(name) }
        await stopPreview(ofRecordingNamed: name)
        try pending.delete(recording)
        previews[name] = nil
        appendTargets[name] = nil
    }

    private func stopPreview(ofRecordingNamed name: String) async {
        guard let preview = previewTasks[name] else {
            return
        }
        preview.cancel()
        await preview.value
    }

    /// 放滿 30 天的真的刪掉（跟文字稿的垃圾桶同一個天數），回刪了幾段。刪不掉的下次再試。
    @discardableResult
    func deleteExpiredDropped(now: Date = Date()) async -> Int {
        let dropped = (try? pending.shelves().dropped) ?? []
        let expired = dropped.filter {
            TranscriptStore.isExpired(trashedAt: $0.droppedAt, now: now)
        }
        var deletedCount = 0
        for item in expired {
            do {
                try await deleteDropped(recordingAt: item.recording.url)
                deletedCount += 1
            } catch {
                DiagnosticLog.shared.record("到期的錄音沒刪掉，下次再試：\(type(of: error))")
            }
        }
        return deletedCount
    }

    // MARK: - 先在手機上轉給人看

    var isPreviewing: Bool {
        previews.values.contains { state in
            if case .transcribing = state {
                return true
            }
            return false
        }
    }

    /// 還沒決定的那段先在手機上轉。字記在進度檔，留下之後整理流水直接沿用，不重轉。
    func startPreview(recordingAt url: URL) {
        let name = url.lastPathComponent
        let isUndecided = RecordingDecisions().choice(forRecordingAt: url) == .undecided
        guard isUndecided, previewTasks[name] == nil, previews[name] != .done else {
            return
        }
        guard settings.transcriptionEngine == .appleOnDevice else {
            previews[name] = .waitsForKeep
            return
        }
        previews[name] = .transcribing(segment: 1, total: 1)
        // 引擎在這裡定死成手機內建：轉到一半去改設定，這一筆也不會改送 OpenAI。
        let job = RecordingTranscriptionJob(
            transcriber: transcriber,
            vocabulary: settings.vocabulary,
            engine: .appleOnDevice
        )
        previewTasks[name] = Task { [weak self] in
            await self?.runPreview(job, recordingAt: url)
        }
    }

    /// 等這一段先轉的跑完；沒有在轉就馬上回來。
    func waitForPreview(ofRecordingNamed name: String) async {
        await previewTasks[name]?.value
    }

    private func runPreview(_ job: RecordingTranscriptionJob, recordingAt url: URL) async {
        let name = url.lastPathComponent
        defer { previewTasks[name] = nil }
        do {
            _ = try await job.transcribe(recordingAt: url) { [weak self] segment, total in
                self?.notePreview(name, segment: segment, total: total)
            }
            previews[name] = .done
        } catch {
            DiagnosticLog.shared.record("留下之前先轉沒成功：\(type(of: error))")
            previews[name] = .failed
        }
    }

    private func notePreview(_ name: String, segment: Int, total: Int) {
        previews[name] = .transcribing(segment: segment, total: total)
        if waitingForPreview.contains(name) {
            showPreviewProgress(of: name)
        }
    }

    /// 按了留下、但手機還在轉：不打斷也不重轉，等它做完再往下走。等的時候「整理中」照樣看得到第幾段。
    /// 等的這一輪被取消（回到前景時取消卡住的續轉），先轉的也一起停：不停的話這一輪收不完，新的一輪開始不了。
    /// 轉好的段都在進度檔裡，之後從停下的那段接著做。
    func finishPreviewBeforeProcessing(_ name: String) async {
        guard let preview = previewTasks[name] else {
            return
        }
        waitingForPreview.insert(name)
        showPreviewProgress(of: name)
        await withTaskCancellationHandler {
            await preview.value
        } onCancel: {
            preview.cancel()
        }
        waitingForPreview.remove(name)
    }

    private func showPreviewProgress(of name: String) {
        guard case let .transcribing(segment, total) = previews[name] else {
            return
        }
        activity = .transcribing(recording: name, segment: segment, totalSegments: total)
    }

    // MARK: - 接著錄要接回哪裡

    /// 一開錄就記，記憶體和磁碟各一份。磁碟寫不進去照錄：這次開著 App 還認得，重開之後會變成獨立一篇。
    func rememberAppendTarget(_ target: AppendTarget, forRecordingNamed name: String) {
        appendTargets[name] = target
        do {
            try RecordingAppendTargets().save(target, forRecordingNamed: name)
        } catch {
            DiagnosticLog.shared.record("接著錄的位置沒存進去：\(type(of: error))")
        }
    }

    func appendTarget(forRecordingAt url: URL) throws -> AppendTarget? {
        if let target = appendTargets[url.lastPathComponent] {
            return target
        }
        return try RecordingAppendTargets().load(forRecordingAt: url)
    }

    /// 要接到這篇的錄音：這次開著 App 記下的，加上磁碟裡之前先放著的。
    private func appendRecordings(to transcriptID: UUID) -> [URL] {
        guard let directory = try? pending.directoryURL() else {
            return []
        }
        let stored = (try? pending.list().map(\.id)) ?? []
        let names = Set(appendTargets.keys).union(stored)
        return names.map { directory.appending(path: $0) }.filter { url in
            let target = try? appendTarget(forRecordingAt: url)
            return target?.transcriptID == transcriptID
        }
    }

    private func hasSavedAppend(to transcriptID: UUID) -> Bool {
        let targets = Array(appendTargetsByTranscript.values) + waitingAppends.map(\.target)
        return targets.contains { $0.transcriptID == transcriptID }
    }

    /// 還有要接到這篇的錄音（錄音中、還沒決定、待轉錄、整理中、等著接）。丟掉的不算。
    func hasUnfinishedAppend(to transcriptID: UUID) -> Bool {
        let decisions = RecordingDecisions()
        return hasSavedAppend(to: transcriptID)
            || appendRecordings(to: transcriptID).contains { url in
                if case .dropped = decisions.choice(forRecordingAt: url) {
                    return false
                }
                return true
            }
    }

    /// 已經留下、會自己接回來的才算；還沒決定的要等使用者按。
    func hasKeptAppend(to transcriptID: UUID) -> Bool {
        hasSavedAppend(to: transcriptID)
            || appendRecordings(to: transcriptID).contains { isKept($0) }
    }
}
