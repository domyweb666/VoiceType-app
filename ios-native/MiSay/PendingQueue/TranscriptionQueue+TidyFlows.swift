import Foundation

/// 走芋音伺服器時的另外三條流水，都用 `+Tidy` 送（2026-12-25）。有文字稿的重轉在 `+Retranscribed`。
extension TranscriptionQueue {
    // MARK: - 剛轉好的那段

    /// 0.3.9 錄音中就先整理、升級時還沒存成一篇的錄音：做好的塊、批號、送到一半的那塊接進這一篇，
    /// 留下之後才不會重扣。現在錄音中什麼都不送，新錄的進度檔裡沒有這些。
    func adoptLiveTidy(
        into transcript: inout Transcript,
        job: RecordingTranscriptionJob,
        recordingAt url: URL
    ) throws {
        let style = settings.polishStyle
        let key = polishSettingsKey
        let progress = try job.loadProgress(for: url)
        guard polisher.currentRoute == .server,
              var round = progress.tidyRound(style: style, polishedWith: key)
        else {
            return
        }
        round.keepPrefix(matching: transcript.rawText)
        transcript.keepTidyRound(round)
    }

    /// 要接回去的原篇還沒有文字稿：接好之後會整篇整理，這段先整理就扣兩次。
    private func isAddingToRaw(_ target: AppendTarget?) -> Bool {
        guard let target, let stored = try? store.load(id: target.transcriptID) else {
            return false
        }
        return stored.draftText == nil && stored.trashedAt == nil
    }

    /// 剛轉好的那段先接回還沒有文字稿的原篇，再整篇整理。不是這種、現在接不了，回 nil。
    func tidyWithRawTarget(_ added: Transcript) async -> Outcome? {
        guard polisher.currentRoute == .server, AIConsent.stored() == .granted,
              isAddingToRaw(appendTargetsByTranscript[added.id])
        else {
            return nil
        }
        let target = mergeIntoAppendTarget(added)
        guard target.id != added.id else {
            return nil
        }
        return await polishWhole(target)
    }

    // MARK: - 接著整理後半段

    /// 前段文字稿、後段口語稿的篇，從沒整理的那塊接著做。每塊送之前、換之前都在最新的存檔裡逐字找，
    /// 找不到就是人改過了，不送也不換。做的時候編輯頁鎖著。
    func continueTidy(_ transcript: Transcript) async -> Outcome {
        // 正開著的那頁手上可能還有沒存的字。
        openEditors[transcript.id]?.save()
        let current = stored(transcript)
        guard let round = current.tidyRound, current.draftText != nil else {
            return .finished(current)
        }
        retranscribing.insert(current.id)
        defer { retranscribing.remove(current.id) }
        var run = TidyRun(continuing: round, of: current, label: "接著整理")
        let end = await tidy(&run) { progress, step in
            var tidied: (piece: String, draft: String)?
            if case let .tidied(piece, draft) = step {
                tidied = (piece, draft)
            }
            return isReplaced(current) {
                $0.keepContinued(progress.round, rest: progress.rest, tidied: tidied)
            }
        }
        switch end {
        case .done:
            let outcome = replaceStored(current) { $0.tidyRound = nil }
            guard case let .finished(finished) = outcome else {
                return outcome
            }
            return await finishPolished(finished)
        case let .short(shortage):
            settings.uncoverAIConsent(current.id)
            let kept = stored(current)
            return .outOfAllowance(kept, shortage.counting(kept))
        case .consentRequired:
            return .awaitingConsent(stored(current))
        case let .failed(failure):
            return .polishFailed(stored(current), failure)
        case .notSaved:
            return .draftNotSaved(stored(current))
        }
    }

    private func isReplaced(
        _ current: Transcript,
        with change: (inout Transcript) -> Void
    ) -> Bool {
        guard case .finished = replaceStored(current, with: change) else {
            return false
        }
        return true
    }

    // MARK: - 再整理一次

    /// 做好的塊存在這一篇的 `repolishRound`，全部好了才換文字稿。中途失敗、App 被關掉，再按一次從沒做的那塊接著做。
    func repolishOnServer(
        _ current: Transcript,
        source: String,
        style: PolishStyle
    ) async -> Outcome {
        let started = current.repolishRound.flatMap { $0.style == style.rawValue ? $0 : nil }
        var run = TidyRun(
            resuming: started ?? TidyRound(style: style),
            of: source,
            label: "再整理",
            isWholeOnly: true
        )
        let end = await tidy(&run) { progress, _ in
            isReplaced(current) { $0.repolishRound = progress.round }
        }
        switch end {
        case .done:
            let draft = PolishChunks.join(run.round.drafts)
            let usedModel = ModelCatalog().usable(settings.polishModel)
            return replaceStored(current) {
                $0.applyRepolish(draft, model: usedModel, style: style)
            }
        case let .short(shortage):
            return .outOfAllowance(stored(current), unchanged(shortage, source))
        case .consentRequired:
            return .polishFailed(current, .consentRequired)
        case let .failed(failure):
            return .polishFailed(current, failure)
        case .notSaved:
            return .draftNotSaved(current)
        }
    }

    /// 文字稿沒動：不管做好幾塊，畫面上都是一個字都沒整理。
    func unchanged(_ shortage: TidyShortage, _ source: String) -> TidyShortage {
        var counted = shortage
        counted.untidiedCharacters = DictationStats.countCharacters(source)
        return counted
    }
}
