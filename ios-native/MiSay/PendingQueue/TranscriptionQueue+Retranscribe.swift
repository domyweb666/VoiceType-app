import Foundation

/// 從錄音重新轉錄（S2-5）：留存區還有這篇的錄音時，用它重轉一次，換掉口語稿，再重新潤飾。
/// 存回同一篇（id 不變），錄音留著不動；進度檔放在留存錄音旁邊，轉完就清。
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
        guard !wouldLoseDraft(transcript) else {
            return .awaitingConsent(transcript)
        }
        settings.coverWithAIConsent(transcript.id)
        // 解碼之前就算在用：背景壓縮不會同時動這個檔（K 審查）。
        inFlight.insert(name)
        retranscribing.insert(transcript.id)
        defer {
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
            engine: settings.transcriptionEngine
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

    private func replaceAndPolish(
        _ transcript: Transcript,
        with rawText: String,
        job: RecordingTranscriptionJob,
        url: URL
    ) async -> Outcome {
        // 轉的時候收回了同意：舊的文字稿留著。
        guard !wouldLoseDraft(transcript) else {
            return .awaitingConsent(transcript)
        }
        guard let updated = saveRetranscribed(rawText, of: transcript, job: job, url: url) else {
            return .storageFailed
        }
        job.cleanUp(recordingAt: url)
        activity = .polishing(recording: transcript.id.uuidString)
        return await polishAndSave(updated)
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

    /// 轉的時候人可能改了標題、標籤，甚至打了字：從存檔裡最新的那份換，改過的文字稿會留一版。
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
