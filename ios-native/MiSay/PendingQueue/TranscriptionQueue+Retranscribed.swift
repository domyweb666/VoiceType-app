import Foundation

/// 有文字稿的篇從錄音重轉（`+Retranscribe`）：新的口語稿、文字稿怎麼一次換上去，走芋音伺服器時怎麼接著做（2026-12-25）。
extension TranscriptionQueue {
    /// 重轉出來的口語稿，跟它的漏字提示、時間對照表。
    struct Retranscribed {
        let text: String
        let possiblyMissing: [Int]?
        let timeline: [TimelineSpan]?
    }

    /// 上次做好的塊，口語稿、模型、潤飾方式、詞彙都一樣才沿用。
    var retranscribedSettingsKey: String {
        let words = RecordingTranscriptionJob.fingerprint(of: settings.vocabulary)
        return "\(polishSettingsKey)|\(words)"
    }

    /// 新的口語稿、文字稿一次換上去，原本的文字稿留一版。
    func swapIn(
        _ spoken: Retranscribed,
        draft: String,
        style: PolishStyle,
        for transcript: Transcript
    ) -> Outcome {
        let usedModel = ModelCatalog().usable(settings.polishModel)
        return replaceStored(transcript) {
            $0.keepReplacedDraft()
            $0.replaceRawText(
                spoken.text,
                possiblyMissing: spoken.possiblyMissing,
                timeline: spoken.timeline
            )
            $0.applyPolish(draft, model: usedModel, style: style)
        }
    }

    /// 做好的塊、編號都在留存錄音旁邊的進度檔。被取消回 nil。
    func tidyAndReplace(
        _ transcript: Transcript,
        with spoken: Retranscribed,
        job: RecordingTranscriptionJob,
        url: URL
    ) async -> Outcome? {
        let style = settings.polishStyle
        let key = retranscribedSettingsKey
        guard let progress = try? job.loadProgress(for: url) else {
            return .progressUnreadable
        }
        var run = TidyRun(
            resuming: progress.tidyRound(style: style, polishedWith: key)
                ?? TidyRound(style: style),
            of: spoken.text,
            label: "重轉後整理",
            isWholeOnly: true
        )
        let end = await tidy(&run) { current, _ in
            var kept = progress
            kept.keep(current.round, polishedWith: key)
            return (try? job.saveProgress(kept, for: url)) != nil
        }
        switch end {
        case .done:
            guard !Task.isCancelled else {
                return nil
            }
            return swapIn(
                spoken,
                draft: PolishChunks.join(run.round.drafts),
                style: style,
                for: transcript
            )
        case let .short(shortage):
            return .outOfAllowance(stored(transcript), unchanged(shortage, spoken.text))
        case .consentRequired:
            return .awaitingConsent(transcript)
        case let .failed(failure):
            return .polishFailed(transcript, failure)
        case .notSaved:
            return .draftNotSaved(transcript)
        }
    }
}
