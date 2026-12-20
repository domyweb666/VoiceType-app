import Foundation

/// 從錄音重新轉錄（S2-5）：留存區還有這篇的錄音時，用它重轉一次，換掉口語稿，再重新潤飾。
/// 存回同一篇（id 不變），錄音留著不動；進度檔放在留存錄音旁邊，口語稿換好才清。
/// 有文字稿的篇（2026-12-20）：新口語稿和新文字稿都好了才一次換上。在那之前存檔一個字都不動，
/// 斷網、沒金鑰、被拒、收回同意、取消、App 被殺，舊的口語稿、文字稿、版本都還在。
/// 還沒有文字稿的篇照舊先換口語稿再整理；一個字都沒轉出來就不換。
extension TranscriptionQueue {
    /// K4：一直留著的是 m4a，先解回 WAV 才切得了段；解一小時要好幾秒，放背景。
    private func recordingForRetranscription(of id: UUID) async -> URL? {
        let retained = retained
        return await Task.detached(priority: .userInitiated) {
            try? retained.wavForRetranscription(of: id)
        }.value
    }

    func retranscribe(_ transcript: Transcript) async -> Outcome? {
        let name = transcript.id.uuidString
        guard !inFlight.contains(name) else {
            return nil
        }
        if let blocked = reasonNotToRetranscribe(transcript) {
            return blocked
        }
        settings.coverWithAIConsent(transcript.id)
        // 解碼之前就算在用：背景壓縮不會同時動這個檔（K 審查）。
        inFlight.insert(name)
        retranscribing.insert(transcript.id)
        defer {
            forgetRequestIfDone(transcript)
            retranscribing.remove(transcript.id)
            finishInFlight(name)
        }
        guard let url = await recordingForRetranscription(of: transcript.id) else {
            return .recordingUnreadable
        }
        defer {
            // 轉錄那一步的進度用錄音檔名記，潤飾那一步用 id 記，兩個都要歸零。
            resetActivity(ifShowing: url.lastPathComponent)
            resetActivity(ifShowing: name)
        }
        let job = RecordingTranscriptionJob(
            transcriber: transcriber,
            vocabulary: settings.vocabulary,
            engine: settings.transcriptionEngine,
            isRetranscription: true
        )
        let rawText: String
        switch await transcribe(url, with: job) {
        case let .success(text):
            rawText = text
        case let .failure(stopped):
            return stopped.value
        }
        return await replaceAndPolish(transcript, with: rawText, job: job, url: url)
    }

    /// 確認頁、同意頁開著的時候，補錄可能剛好接回來：畫面手上的是舊的，照存檔裡最新的看。
    /// 留存的錄音只對得上第一段，重轉會把補錄的字蓋掉。可以重轉回 nil。
    private func reasonNotToRetranscribe(_ transcript: Transcript) -> Outcome? {
        let current: Transcript
        do {
            current = try latest(of: transcript)
        } catch {
            DiagnosticLog.shared.record("重新轉錄先不送，存檔一時讀不到：\(type(of: error))")
            return .storageFailed
        }
        guard current.combinedAt == nil else {
            return .alreadyCombined
        }
        return cannotReplaceDraft(current) ? .awaitingConsent(transcript) : nil
    }

    private func replaceAndPolish(
        _ transcript: Transcript,
        with rawText: String,
        job: RecordingTranscriptionJob,
        url: URL
    ) async -> Outcome? {
        // 轉的時候收回了同意：整理不出新的，舊的留著。
        guard !cannotReplaceDraft(transcript) else {
            return .awaitingConsent(transcript)
        }
        // 一個字都沒轉出來：換上去會把好好的稿蓋掉。進度檔清掉，下次真的重轉。
        guard !Transcript.isBlank(rawText) else {
            job.cleanUp(recordingAt: url)
            return .recordingUnreadable
        }
        guard !hasDraft(transcript) else {
            return await polishThenReplace(transcript, with: rawText, job: job, url: url)
        }
        guard let updated = saveRetranscribed(rawText, of: transcript, job: job, url: url) else {
            return .storageFailed
        }
        job.cleanUp(recordingAt: url)
        activity = .polishing(recording: transcript.id.uuidString)
        return await polishAndSave(updated)
    }

    /// 重轉出來的口語稿，跟它的漏字提示、時間對照表。
    private struct Retranscribed {
        let text: String
        let possiblyMissing: [Int]?
        let timeline: [TimelineSpan]?
    }

    /// 有文字稿的篇：新的文字稿整理好了，才跟新的口語稿一起換上去。
    /// 沒成功時進度檔留著，再按一次不用重轉，整理好的塊也不用重送。
    private func polishThenReplace(
        _ transcript: Transcript,
        with rawText: String,
        job: RecordingTranscriptionJob,
        url: URL
    ) async -> Outcome? {
        let spoken: Retranscribed
        do {
            spoken = try Retranscribed(
                text: rawText,
                possiblyMissing: job.possiblyMissingSegments(forRecordingAt: url),
                timeline: job.timeline(forRecordingAt: url)
            )
        } catch {
            return .progressUnreadable
        }
        activity = .polishing(recording: transcript.id.uuidString)
        let outcome = await polishAndReplace(transcript, with: spoken, job: job, url: url)
        guard case let .finished(updated) = outcome else {
            return outcome
        }
        job.cleanUp(recordingAt: url)
        return await finishPolished(updated)
    }

    /// 全部塊都好了才寫存檔，而且只寫一次；原本的文字稿留一版。被取消回 nil。
    private func polishAndReplace(
        _ transcript: Transcript,
        with spoken: Retranscribed,
        job: RecordingTranscriptionJob,
        url: URL
    ) async -> Outcome? {
        let model = settings.polishModel
        let style = settings.polishStyle
        // 上次做好的塊，口語稿、模型、潤飾方式、詞彙都一樣才沿用。
        let words = RecordingTranscriptionJob.fingerprint(of: settings.vocabulary)
        let key = "\(polishSettingsKey)|\(words)"
        let kept = try? job.polishedChunks(
            matching: spoken.text,
            polishedWith: key,
            forRecordingAt: url
        )
        let result = await polishInChunks(
            spoken.text,
            model: model,
            style: style,
            label: "重轉後整理",
            kept: kept ?? []
        ) { drafts in
            job.savePolished(drafts, of: spoken.text, polishedWith: key, forRecordingAt: url)
        }
        switch result {
        case let .success(draft):
            // 最後一塊剛回來就按了取消：也不換。
            guard !Task.isCancelled else {
                return nil
            }
            let usedModel = ModelCatalog().usable(model)
            return replaceStored(transcript) {
                $0.keepReplacedDraft()
                $0.replaceRawText(
                    spoken.text,
                    possiblyMissing: spoken.possiblyMissing,
                    timeline: spoken.timeline
                )
                $0.applyPolish(draft, model: usedModel, style: style)
            }
        case .failure(.consentRequired):
            return .awaitingConsent(transcript)
        case let .failure(failure):
            return .polishFailed(transcript, failure)
        }
    }

    /// 點名的記錄只給還沒有文字稿、等著續做的篇用；使用者自己取消的也不續做。
    private func forgetRequestIfDone(_ transcript: Transcript) {
        if Task.isCancelled || hasDraft(transcript) {
            settings.uncoverAIConsent(transcript.id)
        }
    }

    /// 「跟 Apple 本機比」（2026-12-09 米：「兩個並存，先比」）：留存的錄音用 Apple 本機再轉一次，只回字，
    /// 不存、不動這一篇。這篇正在整理或重轉時回 nil（不同時動同一個錄音檔）；讀不到錄音丟 `cannotRead`。
    func transcribeWithApple(_ transcript: Transcript) async throws -> String? {
        let name = transcript.id.uuidString
        guard !inFlight.contains(name) else {
            return nil
        }
        inFlight.insert(name)
        defer {
            resetActivity(ifShowing: name)
            finishInFlight(name)
        }
        guard let url = await recordingForRetranscription(of: transcript.id) else {
            throw WAVSegmenter.Failure.cannotRead
        }
        return try await AppleTranscriber
            .transcribe(recordingAt: url) { [weak self] segment, total in
                self?.activity = .transcribing(
                    recording: name,
                    segment: segment,
                    totalSegments: total
                )
            }
    }

    /// 還沒有文字稿的篇。轉的時候人可能改了標題、標籤：從存檔裡最新的那份換。
    /// 存檔一時讀不到、存不進去回 nil；轉好的段在進度檔裡，再來不用重送。
    private func saveRetranscribed(
        _ rawText: String,
        of transcript: Transcript,
        job: RecordingTranscriptionJob,
        url: URL
    ) -> Transcript? {
        do {
            var updated = try latest(of: transcript)
            try updated.replaceRawText(
                rawText,
                possiblyMissing: job.possiblyMissingSegments(forRecordingAt: url),
                timeline: job.timeline(forRecordingAt: url)
            )
            try saveKeepingUserFields(&updated)
            return updated
        } catch {
            return nil
        }
    }
}
