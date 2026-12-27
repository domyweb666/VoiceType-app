import Foundation

/// 走芋音伺服器的整理（2026-12-25）。跟自己的金鑰那條（`+Polishing`）差在三件事：
/// 1. 每塊的編號、批號、當時的詞彙先存好才送，存不進去就不送；收到結果才清。
/// 2. 額度不夠：一塊都沒做就留口語稿，做到一半的把做好的當文字稿、後面接口語稿。
/// 3. 伺服器說不行就記下來（`TidyRound.stoppedAt`），之後不自動再送，等使用者按。
/// 再整理一次、重轉、接著整理後半段在 `+TidyFlows`，共用這裡的 `tidy`。
extension TranscriptionQueue {
    /// 一塊一塊送到做完或停下。`store` 存進度，回 false 就停。
    func tidy(
        _ run: inout TidyRun,
        store: (TidyRun, TidyRun.Step) -> Bool
    ) async -> TidyRun.End {
        var status: ServerStatus?
        var hasAsked = polisher.currentRoute != .server
        while true {
            run.skipBlanks()
            if !hasAsked, !run.rest.isEmpty, !run.isResending, run.shortened == nil {
                hasAsked = true
                // 讀不到就照送，讓伺服器決定。
                status = try? await polisher.serverStatus()
                if let shortage = status.flatMap({ run.shortage(before: $0) }) {
                    return stop(&run, shortage, store: store)
                }
            }
            let isFree = status?.isPlus == false
            let minCharacters = isFree ? status?.rules.freeMinChars : nil
            guard let pick = run.next(minCharacters: minCharacters) else {
                return .done
            }
            if let end = await send(pick, of: &run, store: store) {
                return end
            }
        }
    }

    /// 送一塊。回 nil 就接著做下一塊。
    private func send(
        _ pick: TidyPlan.Pick,
        of run: inout TidyRun,
        store: (TidyRun, TidyRun.Step) -> Bool
    ) async -> TidyRun.End? {
        let request = run.round.prepare(pick.text, vocabulary: settings.vocabulary)
        run.round.stoppedAt = nil
        guard store(run, .sending) else {
            return .notSaved
        }
        switch await tidyChunk(request, label: "\(run.label) \(request.style)") {
        case let .success(reply):
            run.round.finish(pick.text, draft: reply.text)
            run.rest = pick.rest
            guard store(run, .tidied(piece: pick.text, draft: reply.text)) else {
                return .notSaved
            }
            guard let refusal = run.shortened else {
                return nil
            }
            let left = reply.charge.left ?? 0
            return stop(&run, TidyShortage(refusal: refusal, left: left), store: store)
        case .failure(.consentRequired):
            return .consentRequired
        case let .failure(.server(refusal)) where refusal.isOutOfAllowance:
            // 伺服器沒做也沒扣，這個編號不用留。
            run.round.sending = nil
            if run.shorten(pick, after: refusal) {
                return nil
            }
            return stop(&run, TidyShortage(refusal: refusal), store: store)
        case let .failure(failure):
            run.round.note(failure)
            _ = store(run, .stopped)
            return .failed(failure)
        }
    }

    private func stop(
        _ run: inout TidyRun,
        _ shortage: TidyShortage,
        store: (TidyRun, TidyRun.Step) -> Bool
    ) -> TidyRun.End {
        run.round.stoppedAt = Date()
        _ = store(run, .stopped)
        return .short(shortage)
    }

    /// 送一塊並記進診斷紀錄。只有「接著整理」會在換回自己的金鑰之後走到那條路。
    func tidyChunk(
        _ request: TidyRequest,
        label: String
    ) async -> Result<TidyReply, OpenAIClient.Failure> {
        guard polisher.currentRoute == .server else {
            let style = PolishStyle(rawValue: request.style) ?? settings.polishStyle
            let model = settings.polishModel
            return await polishChunk(request.text, model: model, style: style, label: label).map {
                TidyReply(
                    text: $0,
                    charge: ServerCharge(plan: nil, unit: nil, cost: nil, left: nil)
                )
            }
        }
        let startedAt = Date()
        do {
            let reply = try await polisher.tidy(request)
            let waited = Int(Date().timeIntervalSince(startedAt))
            DiagnosticLog.shared.record(
                "\(label)，等了 \(waited) 秒，\(request.text.count) 字變 \(reply.text.count) 字"
            )
            // 跟自己的金鑰那條一樣，太長的段在手機上補切（`polishChunk`）。
            let text = ParagraphRecut.recut(reply.text)
            return .success(TidyReply(text: text, charge: reply.charge))
        } catch OpenAIClient.Failure.consentRequired {
            return .failure(.consentRequired)
        } catch let failure as OpenAIClient.Failure {
            logPolishFailure(failure, label: label, startedAt: startedAt)
            return .failure(failure)
        } catch {
            logPolishFailure(error, label: label, startedAt: startedAt)
            return .failure(.malformedResponse)
        }
    }

    // MARK: - 還沒有文字稿的篇

    /// `isFresh`：剛轉好的那篇，一個字都沒整理也要通知口語稿好了。
    func tidyAndSave(_ transcript: Transcript, isFresh: Bool) async -> Outcome {
        // 一個字都沒轉出來：伺服器不收空的，跟以前送出去被拒的結局一樣。
        guard !Transcript.isBlank(transcript.rawText) else {
            return .polishFailed(transcript, .rejected(statusCode: Self.blankTextStatus))
        }
        var run = TidyRun(
            resuming: transcript.openTidyRound(style: settings.polishStyle),
            of: transcript.rawText,
            label: "整理"
        )
        let end = await tidy(&run) { progress, _ in
            var kept = transcript
            kept.keepTidyRound(progress.round)
            return isKept(&kept)
        }
        switch end {
        case .done:
            var polished = transcript
            polished.applyPolish(
                PolishChunks.join(run.round.drafts),
                model: ModelCatalog().usable(settings.polishModel),
                style: run.round.polishStyle
            )
            guard isKept(&polished) else {
                return .draftNotSaved(stored(transcript))
            }
            return await finishPolished(polished)
        case let .short(shortage):
            return await keepTidiedPart(of: run, for: transcript, shortage, isFresh: isFresh)
        case .consentRequired:
            return keepingRaw(stored(transcript))
        case let .failed(failure):
            return .polishFailed(stored(transcript), failure)
        case .notSaved:
            return .draftNotSaved(stored(transcript))
        }
    }

    private static let blankTextStatus = 400

    /// 額度不夠。一塊都沒做：留口語稿。做了一半：做好的當文字稿，後面接口語稿。
    /// 標題照平常取：取標題不扣點，前段文字稿加後段口語稿比只看前段準，之後接著整理也不用再取一次。
    private func keepTidiedPart(
        of run: TidyRun,
        for transcript: Transcript,
        _ shortage: TidyShortage,
        isFresh: Bool
    ) async -> Outcome {
        guard !Transcript.isBlank(PolishChunks.join(run.round.drafts)) else {
            settings.uncoverAIConsent(transcript.id)
            let kept = mergeIntoAppendTarget(stored(transcript))
            if isFresh {
                postReadyNotice(for: kept, isPolished: false)
            }
            return .outOfAllowance(kept, shortage.counting(kept))
        }
        var partial = transcript
        partial.applyPartialTidy(
            run.round,
            rest: run.rest,
            model: ModelCatalog().usable(settings.polishModel)
        )
        guard isKept(&partial) else {
            return .draftNotSaved(stored(transcript))
        }
        let outcome = await finishPolished(partial)
        guard case let .finished(finished) = outcome else {
            return outcome
        }
        // 接回還沒有文字稿的原篇、整篇又整理完了，就沒有剩的。
        guard finished.draftText == nil || finished.isPartlyTidied else {
            return outcome
        }
        return .outOfAllowance(finished, shortage.counting(finished))
    }

    private func isKept(_ transcript: inout Transcript) -> Bool {
        do {
            try saveKeepingUserFields(&transcript)
            return true
        } catch {
            DiagnosticLog.shared.record("整理的進度存不進去：\(type(of: error))")
            return false
        }
    }

    /// 存檔裡最新的那份（帶著剛存的進度）；讀不到就用手上的。
    func stored(_ transcript: Transcript) -> Transcript {
        (try? latest(of: transcript)) ?? transcript
    }
}
