import Foundation

/// 口語稿存進歷史、錄音搬進留存區（2026-12-25 從 `TranscriptionQueue.swift` 拆出來，順序沒有改）。
extension TranscriptionQueue {
    /// 口語稿落地之後才准把錄音搬離待轉錄（安全標準二）；搬好之後才清進度檔，
    /// 不然錄音搬不走時進度也沒了，下一輪只能整段重送。S2-5 起錄音不刪，搬進留存區等文字稿存好再留 7 天。
    func saveRawThenRetainRecording(
        _ rawText: String,
        recordingAt url: URL,
        job: RecordingTranscriptionJob
    ) -> Result<Transcript, StoppedOutcome> {
        let name = url.lastPathComponent
        let transcript: Transcript
        let target: AppendTarget?
        do {
            target = try appendTarget(forRecordingAt: url)
            transcript = try makeTranscript(rawText, recordingAt: url, job: job)
            try store.save(transcript)
        } catch RecordingTranscriptionJob.Failure.cannotReadProgress {
            return .failure(StoppedOutcome(value: .progressUnreadable))
        } catch RecordingAppendTargets.Failure.cannotRead {
            return .failure(StoppedOutcome(value: .progressUnreadable))
        } catch {
            return .failure(StoppedOutcome(value: .storageFailed))
        }
        appendTargets[name] = nil
        RecordingAppendTargets().delete(forRecordingAt: url)
        if let target {
            appendTargetsByTranscript[transcript.id] = target
        }
        do {
            try retained.retain(recordingAt: url, for: transcript.id)
        } catch {
            return .failure(StoppedOutcome(value: .recordingNotDeleted(transcript)))
        }
        job.cleanUp(recordingAt: url)
        RecordingMarks().delete(forRecordingAt: url)
        // 錄音已經搬走，記號留著也沒有東西可以送；刪不掉不算錯。
        try? RecordingDecisions().clear(forRecordingAt: url)
        return .success(transcript)
    }

    /// 進度檔一時讀不到就丟錯：id 對不上會多一篇，錄音與進度都還在，下一輪再來。
    private func makeTranscript(
        _ rawText: String,
        recordingAt url: URL,
        job: RecordingTranscriptionJob
    ) throws -> Transcript {
        let name = url.lastPathComponent
        let duration = (try? pending.list().first { $0.id == name }?.durationSeconds) ?? 0
        var transcript = try Transcript(
            id: job.transcriptID(forRecordingAt: url),
            durationSeconds: duration,
            rawText: rawText,
            possiblyMissingSegments: job.possiblyMissingSegments(forRecordingAt: url),
            polishedChunks: job.polishedChunks(
                matching: rawText,
                polishedWith: polishSettingsKey,
                forRecordingAt: url
            )
        )
        let marks = RecordingMarks().load(forRecordingAt: url)
        transcript.marks = marks.isEmpty ? nil : marks
        transcript.timeline = try job.timeline(forRecordingAt: url)
        try adoptLiveTidy(into: &transcript, job: job, recordingAt: url)
        return transcript
    }
}
