import Foundation

/// 潤飾這一步（片 D4、D6、S2-3）：口語稿已在歷史，切成塊一塊一塊送，每塊好了就存進這一篇；
/// 失敗再來只送還沒好的塊。全部好了才接成文字稿。
extension TranscriptionQueue {
    /// 片 D6「重試潤飾」：口語稿已在歷史，只重送潤飾，成功就存回同一篇。
    /// 這篇已經在潤飾（自動續做、面板、詳情頁其中一邊）就回 nil，不同時花兩次錢。
    /// 前段文字稿、後段口語稿的篇，從沒整理的那塊接著做（`continueTidy`）。
    func retryPolish(_ transcript: Transcript) async -> Outcome? {
        let name = transcript.id.uuidString
        guard !inFlight.contains(name) else {
            return nil
        }
        // 等的時候已經接回原篇：再整理會多存一篇重複的，直接回接好的那篇。
        if let targetID = mergedAppends[transcript.id] {
            let target = try? store.load(id: targetID)
            return target.map { Outcome.finished($0) }
        }
        // 手上那份可能是舊的：別處整理好了、接過錄音，就不用再送。
        // 存檔一時讀不到就不送：拿舊的去潤飾會白花錢，也可能蓋掉新的。
        let current: Transcript
        do {
            current = try latest(of: transcript)
        } catch {
            DiagnosticLog.shared.record("潤飾先不送，存檔一時讀不到：\(type(of: error))")
            return .polishFailed(transcript, .malformedResponse)
        }
        guard current.draftText == nil || current.isPartlyTidied else {
            return .finished(current)
        }
        activity = .polishing(recording: name)
        inFlight.insert(name)
        defer {
            resetActivity(ifShowing: name)
            finishInFlight(name)
        }
        guard current.draftText == nil else {
            return await continueTidy(current)
        }
        return await polishAndSave(current)
    }

    /// 失敗時帶回去的那一篇已經存了做好的塊，下次拿它重試就從下一塊接著做。
    /// `isFresh` 是剛轉好的那篇，只有走芋音伺服器時看（`tidyAndSave`）。
    func polishAndSave(_ transcript: Transcript, isFresh: Bool = false) async -> Outcome {
        guard polisher.currentRoute == .ownKey else {
            return await tidyAndSave(transcript, isFresh: isFresh)
        }
        let model = settings.polishModel
        let style = settings.polishStyle
        // 口語稿被改過、塊數對不上：做好的塊不能用，從頭來。
        let done = transcript.tidiedChunks
        let chunks = TidyPlan.chunks(of: transcript.rawText, after: done.sources)
        var working = transcript
        var drafts = done.drafts
        for index in drafts.count ..< chunks.count {
            let label = "潤飾 \(model) \(style.rawValue) 第 \(index + 1)/\(chunks.count) 塊"
            switch await polishChunk(chunks[index], model: model, style: style, label: label) {
            case let .success(draft):
                drafts.append(draft)
            case .failure(.consentRequired):
                return keepingRaw(working)
            case let .failure(failure):
                return .polishFailed(working, failure)
            }
            guard index < chunks.count - 1 else {
                break
            }
            working.polishedChunks = drafts
            working.noteOwnKeyChunks(Array(chunks.prefix(drafts.count)))
            do {
                try saveKeepingUserFields(&working)
            } catch {
                return .draftNotSaved(transcript)
            }
        }
        var polished = working
        let usedModel = ModelCatalog().usable(model)
        polished.applyPolish(PolishChunks.join(drafts), model: usedModel, style: style)
        do {
            try saveKeepingUserFields(&polished)
        } catch {
            return .draftNotSaved(working)
        }
        return await finishPolished(polished)
    }

    /// 說過不要的人，接著錄的那段直接用口語稿接回原篇。還沒決定的先留成獨立一篇，由叫的人問；
    /// 問不到（面板收了、滑掉、自動續轉）就叫 `mergeIntoAppendTarget` 用口語稿接。
    func keepingRaw(_ transcript: Transcript) -> Outcome {
        guard AIConsent.stored() == .declined else {
            return .awaitingConsent(transcript)
        }
        return .awaitingConsent(mergeIntoAppendTarget(transcript))
    }

    /// 存好之後：接著錄的那段接回原篇、發「文字稿好了」，再替這篇取標題。
    /// 通知不等標題：在背景時手機給的時間不多，等標題可能等到 App 被暫停，通知就發不出去。
    /// 併進原篇、還在等著併的那段不取：它會變成原篇的一部分，標題歸原篇。
    func finishPolished(_ polished: Transcript) async -> Outcome {
        settings.uncoverAIConsent(polished.id)
        let finished = mergeIntoAppendTarget(polished)
        guard finished.id == polished.id || finished.draftText != nil else {
            return await polishWhole(finished)
        }
        // 只整理好前段的，不說整理好了。
        postReadyNotice(for: finished, isPolished: !polished.isPartlyTidied)
        guard finished.id == polished.id, !isWaitingToAppend(polished.id) else {
            return .finished(finished)
        }
        return await .finished(addingAutoTitle(to: finished))
    }

    /// 補錄接回還沒有文字稿的原篇，只接了口語稿：整篇走「整理這篇」那條路，沒成功就停在口語稿。
    /// 原篇可能正開著：先鎖起來（跟重新轉錄共用同一份名單），做完那頁會換成新的。
    func polishWhole(_ target: Transcript) async -> Outcome {
        guard !Task.isCancelled else {
            return .finished(target)
        }
        retranscribing.insert(target.id)
        defer {
            retranscribing.remove(target.id)
            // 鎖著的時候又補錄的那段接不進來，現在接。
            mergeWaiting(into: target.id)
        }
        return await retryPolish(target) ?? .finished(target)
    }

    /// 2026-12-15 米：「你看了我的文稿後自己判斷標題該寫什麼，就幫我填寫上去」（`AutoTitle`）。
    /// 剛存的這份就是存檔裡最新的：人已經取了標題、整理到一半被丟進垃圾桶的都不送，不花這次錢。
    /// 取不到不算整理失敗：記一筆（只記錯在哪、等了幾秒），照常回整理好的那篇。重試交給 `Polisher`。
    private func addingAutoTitle(to finished: Transcript) async -> Transcript {
        guard finished.title == nil, finished.trashedAt == nil, let text = finished.draftText else {
            return finished
        }
        let vocabulary = settings.vocabulary
        let startedAt = Date()
        let title: String
        do {
            title = try await polisher.title(text: text, vocabulary: vocabulary)
        } catch {
            let waited = Int(Date().timeIntervalSince(startedAt))
            DiagnosticLog.shared.record("取標題失敗，等了 \(waited) 秒：\(error)")
            return finished
        }
        let waited = Int(Date().timeIntervalSince(startedAt))
        DiagnosticLog.shared.record("取標題 \(Polisher.titleModel)，等了 \(waited) 秒，\(title.count) 字")
        return saveAutoTitle(title, for: finished)
    }

    /// 等標題的這幾秒，人可能自己打了標題、改了字：照存檔裡最新的那份，標題還是空的才填，而且只動標題。
    /// 已經不在清單（丟進垃圾桶、刪掉）就不填；存不進去記一筆，回手上那份。
    func saveAutoTitle(_ title: String, for finished: Transcript) -> Transcript {
        do {
            guard var stored = try store.load(id: finished.id) else {
                return finished
            }
            guard stored.title == nil else {
                return stored
            }
            stored.title = title
            stored.updatedAt = Date()
            try store.save(stored)
            return stored
        } catch {
            DiagnosticLog.shared.record("取好的標題存不進去：\(type(of: error))")
            return finished
        }
    }

    /// 存檔裡最新的那份；已經不在清單、存檔壞了就用手上的。一時讀不到丟錯：手上的可能是舊的。
    func latest(of transcript: Transcript) throws -> Transcript {
        let stored = try ignoringBroken { try store.load(id: transcript.id) }
        return stored ?? transcript
    }

    /// 潤飾要好幾分鐘，這段時間人可能改了標題、標籤（還沒有文字稿的篇也能取標題）；流水手上的是開始時那份，
    /// 存之前把人改的換成存檔裡最新的，不然會蓋回去。存檔壞了就照手上的存（壞的會先另存）；
    /// 一時讀不到就丟錯不存，口語稿還在，之後再整理一次。
    /// 這段時間被丟進垃圾桶的，存在垃圾桶那份，不放回清單。
    func saveKeepingUserFields(_ transcript: inout Transcript) throws {
        let id = transcript.id
        if let stored = try ignoringBroken({ try store.load(id: id) }) {
            transcript.keepUserFields(from: stored)
        } else if let trashed = try ignoringBroken({ try store.loadFromTrash(id: id) }) {
            transcript.keepUserFields(from: trashed)
            try store.saveInTrash(transcript)
            return
        }
        try store.save(transcript)
    }

    private func ignoringBroken(_ read: () throws -> Transcript?) throws -> Transcript? {
        do {
            return try read()
        } catch TranscriptStore.Failure.unreadable {
            return nil
        }
    }

    func polishChunk(
        _ chunk: String,
        model: String,
        style: PolishStyle,
        label: String
    ) async -> Result<String, OpenAIClient.Failure> {
        let startedAt = Date()
        do {
            let draft = try await polisher.polish(
                rawText: chunk,
                model: model,
                style: style,
                vocabulary: settings.vocabulary
            )
            let waited = Int(Date().timeIntervalSince(startedAt))
            DiagnosticLog.shared.record(
                "\(label)，等了 \(waited) 秒，\(chunk.count) 字變 \(draft.count) 字"
            )
            // U3b：潤飾的結果記給設定頁，看得出 Claude 金鑰能不能用。走芋音伺服器時沒用到那把金鑰。
            if polisher.currentRoute == .ownKey {
                APIKeyHealth().recordTranscribed()
            }
            // 提示詞要求一段最多一百字，模型守不住：太長的段在手機上補切。
            return .success(ParagraphRecut.recut(draft))
        } catch OpenAIClient.Failure.consentRequired {
            // 沒同意不是出錯，不記。
            return .failure(.consentRequired)
        } catch let failure as OpenAIClient.Failure {
            logPolishFailure(failure, label: label, startedAt: startedAt)
            return .failure(APIKeyHealth.noted(failure))
        } catch {
            logPolishFailure(error, label: label, startedAt: startedAt)
            return .failure(.malformedResponse)
        }
    }

    func logPolishFailure(_ error: Error, label: String, startedAt: Date) {
        let waited = Int(Date().timeIntervalSince(startedAt))
        DiagnosticLog.shared.record("\(label)失敗，等了 \(waited) 秒：\(error)")
    }
}
