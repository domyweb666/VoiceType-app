import SwiftUI

/// 補錄不離開這頁（2026-11-24 Y4）：按麥克風或「⋯ → 接著錄」，錄音面板直接升在這頁上，整理好字回到這裡。
/// 存檔順序寫在 `TranscriptionQueue+Append.swift`。這頁要守的是：開錄前先存；這頁開著時，
/// 只有這頁會寫這篇的存檔（`takeIn`）；接之前先讓編輯框把手上的字交出來，換字之後它才不會拿舊的蓋回來。
extension TranscriptDetailView {
    static let waitingNote = "剛才錄的整理好了，按「完成」就放進來。"
    /// 沒同意送 AI 的：接回來的是口語稿，不說「整理好」。
    static let waitingRawNote = "剛才錄的轉成文字了，按「完成」就放進來。"
    static let takenInNote = "剛才錄的放進來了。"
    static let movedToEndNote = "剛才錄的那段找不到原本的位置（那附近改過了），接在最後面。"
    static let pendingNote = "整理好會放回這篇，可以先繼續寫。"
    static let undecidedNote = "先放著了。到錄音頁右上的「還沒決定」按整理，就會放回這篇。"
    static let pendingRawNote = "轉成文字後會放回這篇，可以先繼續寫。"

    /// 面板、登記成「正開著」、鍵盤收起來時接上等著的那段。包在這裡，主檔的 body 不用再長。
    func withRecording(_ content: some View) -> some View {
        content
            .sheet(isPresented: $showsRecorder, onDismiss: recorderClosed) {
                RecordingSheetView(
                    queue: queue,
                    recorder: recorder,
                    onOpenTranscript: { _ in },
                    onOpenSettings: {},
                    appendingTo: transcript.id,
                    insertingAt: recordInsertion,
                    isInEditor: true,
                    start: recorderStart,
                    onSetAside: { recordingSetAside = $0 }
                )
                .presentationDetents([.medium])
                .presentationCornerRadius(Token.Shape.radiusSheet)
            }
            .onChange(of: isEditing) { _, editing in
                if !editing {
                    typingEnded()
                }
            }
            // 剛改對的詞記下來了，底下講一聲。
            .onChange(of: AppSettings.shared.autoAddedVocabulary) { old, new in
                noteLearned(new.filter { !old.contains($0) })
            }
            // 重新轉錄可能是上一次打開時按的，這頁等它做完換成新的。
            .onChange(of: isRetranscribing) { _, isRunning in
                if !isRunning {
                    reloadFromStore()
                }
            }
            // 整理「接著錄還沒接回去的那段」時，這頁會換成接好的原篇。
            .onChange(of: transcript.id) { old, _ in
                queue.closeEditor(token: editorToken, for: old)
                registerEditor()
            }
    }

    func registerEditor() {
        let editor = TranscriptionQueue.OpenEditor(
            token: editorToken,
            save: saveHand,
            takeIn: { added, insertion in takeIn(added, at: insertion) }
        )
        queue.openEditor(editor, for: transcript.id)
    }

    /// 只存，不收鍵盤也不取消登記：右滑返回滑到一半可能又放回來，人還在這頁。
    /// 整理中不存（跟自動存同一條規矩），離開時 `leaveEditor` 會再收一次尾。
    private func saveHand() {
        guard !isLocked else {
            return
        }
        flushAutosave()
        flushTitle()
    }

    /// 離開這頁：編輯框交出最後的字、存好、登記取消，才把等著的那段直接接進存檔。順序不能換。
    func leaveEditor() {
        endTyping()
        isEditing = false
        isTitleFocused = false
        flushAutosave()
        flushTitle()
        queue.closeEditor(token: editorToken, for: transcript.id)
        queue.mergeWaiting(into: transcript.id)
    }

    /// 系統的編輯框要等它真的收完鍵盤，最後選的字才會交出來；米說自己的在 `takeIn` 裡就收得完。
    private func typingEnded() {
        guard !usesPlainEditor else {
            // 注音選到一半的先定下來，才不會把半截注音當成改過的字。
            endTyping()
            mergeThenLearn()
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Self.focusDelayMilliseconds))
            mergeThenLearn()
        }
    }

    /// 整理中不存：會拿舊的那份蓋掉流水剛存的（跟自動存同一條規矩）。
    private func mergeThenLearn() {
        queue.mergeWaiting(into: transcript.id)
        guard !isLocked else {
            return
        }
        flushAutosave()
        CorrectedWordsRunner.start(only: transcript.id)
    }

    private func noteLearned(_ words: [String]) {
        if let message = Self.learnedNote(words) {
            showNote(message)
        }
    }

    /// 「芋音學會了：茄記（從你改的字學到）」；沒有新詞回 nil。清單頁也講這一句（`TranscriptListView+Deletion`）。
    /// 2026-12-20 米：「開工」，依 12/20 交接：「記住了」看不出是誰記住、從哪裡來的。
    static func learnedNote(_ words: [String]) -> String? {
        words.isEmpty
            ? nil
            : "芋音學會了：" + words.joined(separator: "、") + "（從你改的字學到）"
    }

    var isRetranscribing: Bool {
        queue.retranscribing.contains(transcript.id)
    }

    /// 整理中，或這篇正在重新轉錄：整篇等一下會換掉，不給改字。
    var isLocked: Bool {
        isPolishing || isRetranscribing
    }

    var hasUnsavedDraft: Bool {
        transcript.draftText != nil && draftEdit != transcript.draftText
    }

    /// K3「⋯ → 接著錄」：接在這篇最後面。
    func appendRecording() {
        startRecording(at: nil)
    }

    /// 2026-11-09 米：打字時按麥克風，錄好的那段插在游標的位置（中間補內容）。
    func insertRecording(at offset: Int) {
        startRecording(at: offset)
    }

    /// 位置照存好的那份記，所以先存；存不進去就不開（狀態條已經講了）。一次只錄一段。
    private func startRecording(at offset: Int?) {
        guard !recorder.isRecording else {
            showNote("正在錄另一段，先到「錄音」按停止。")
            return
        }
        flushAutosave()
        flushTitle()
        guard !hasUnsavedDraft else {
            return
        }
        recordInsertion = offset.map { InsertionPoint(offset: $0, in: draftEdit) }
        endTyping()
        isEditing = false
        isTitleFocused = false
        recordingSetAside = nil
        recorderStart = .record
        showsRecorder = true
    }

    /// 剛才那段按了「不要這段」：底下講一聲、給復原。正在整理、存不進去那幾句比較要緊，先讓它們講。
    var droppedRecording: PendingRecordings.Recording? {
        guard let recordingSetAside, recordingSetAside.kind == .dropped, !isTyping else {
            return nil
        }
        switch statusKind {
        case .polishing, .polishFailed, .saveFailed, .titleSaveFailed:
            return nil
        default:
            return recordingSetAside.recording
        }
    }

    /// 復原：回到「這段要留嗎？」。要接回哪個位置存在錄音旁邊，不用重記。
    func undoDrop(_ recording: PendingRecordings.Recording) {
        recordingSetAside = nil
        do {
            try queue.restoreDropped(recordingAt: recording.url)
            recorderStart = .decide(recording.url)
            showsRecorder = true
        } catch {
            showNote(RecordingSheetView.undoFailed)
        }
    }

    /// 面板收起來，那段還在整理或等網路：講一聲會回到哪裡。已經接好的這時才看得到，現在播。
    private func recorderClosed() {
        if recordingSetAside?.kind == .later {
            showNote(Self.undecidedNote)
        } else if recordingSetAside == nil, queue.hasKeptAppend(to: transcript.id) {
            showNote(AIConsentRequest.isNeeded ? Self.pendingRawNote : Self.pendingNote)
        }
        playLandings()
    }

    /// 編輯框馬上交出最後的字（注音選到一半的先定下來），`draftEdit` 才是真的。
    private func endTyping() {
        if usesPlainEditor {
            editorHandle.endTyping()
        } else if isSystemEditorFocused {
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil,
                from: nil,
                for: nil
            )
        }
    }

    /// 流水整理好一段要接回這篇。從讀存檔到換上畫面一口氣做完，中間沒有別人能寫。
    private func takeIn(
        _ added: Transcript,
        at insertion: InsertionPoint?
    ) -> TranscriptionQueue.TakeInResult {
        guard !isEditing, !isLocked else {
            showNote(added.draftText == nil ? Self.waitingRawNote : Self.waitingNote)
            return .busy
        }
        endTyping()
        flushAutosave()
        guard !hasUnsavedDraft else {
            return .busy
        }
        let before = currentText
        let merged: Transcript
        let movedToEnd: Bool
        do {
            let store = TranscriptStore()
            guard var updated = try store.load(id: transcript.id), updated.trashedAt == nil else {
                return .refused
            }
            movedToEnd = TranscriptionQueue.append(added, to: &updated, at: insertion)
            try store.save(updated)
            merged = updated
        } catch TranscriptStore.Failure.cannotRead, TranscriptStore.Failure.keychainUnavailable {
            // 存檔一時讀不到：先等，不留成獨立一篇。
            return .busy
        } catch {
            DiagnosticLog.shared.record("接著錄：接不回正在編輯的那篇 \(type(of: error))")
            return .refused
        }
        transcript = merged
        draftEdit = merged.draftText ?? ""
        land(added, from: before, to: merged.displayText, movedToEnd: movedToEnd)
        // 還沒有文字稿的篇沒有編輯框可以捲。
        if merged.draftText != nil {
            reveal(EditHistory.changeEnd(from: before, to: merged.displayText))
        }
        return .taken(merged)
    }

    /// 捲到插進來那段的後面。等編輯框換上新的字才捲得到；系統的編輯框要有焦點才放得了游標。
    private func reveal(_ offset: Int) {
        guard usesPlainEditor else {
            jump(to: offset ..< offset)
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Self.jumpDelayMilliseconds))
            jumpTarget = offset ..< offset
        }
    }
}
