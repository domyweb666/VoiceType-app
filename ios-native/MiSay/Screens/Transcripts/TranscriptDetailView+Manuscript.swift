import SwiftUI

/// 稿子上的手感（2026-12-20 米：「開工」，依 12/20 交接）：補錄卡進去、這次的小結、字數目標、
/// 上次停在這裡。芋音是編輯平台，同一張稿會一直長大，所以只講「這一次」，沒有完成畫面。
/// 「剛補的」「上次停在這裡」只有預設的編輯框畫得出來；舊的那種照舊能用，只是沒有標記。
extension TranscriptDetailView {
    /// 這一塊的狀態收在一起，主檔只放一個欄位。
    struct ManuscriptFeel {
        /// 已經接進稿子、還沒播的補錄：錄音面板還蓋著，收掉了才看得到。
        var landings: [Landing] = []
        /// 面板早就收了才接回來的次數（震一下用）。
        var landedCount = 0
        var recap: PolishRecap?
        var recapTask: Task<Void, Never>?
        /// 現在這句小結是比哪兩份字算出來的；點了就搬到 `openedRecap`，那張頁打開。
        var recapPair: PolishRecapPair?
        var openedRecap: PolishRecapPair?
        /// 這次打開已經為哪個目標打過勾：同一個目標只打一次。
        var stampedGoal: Int?
        var stampCount = 0
        /// 注音選到一半時的注音也算在字數裡，所以選字前的字數先記著，選好才拿來比。
        var countBeforeComposing: Int?
        var hasResumed = false
    }

    /// 一段接好的補錄。
    struct Landing {
        /// 在稿子裡的範圍（UTF-16）；原本是空的稿子不標，是 nil。
        var range: NSRange?
        let spoken: String
        /// 接進來的是口語稿（那段沒整理過，或這篇還沒有文字稿）就沒有小結可以講。
        let polished: String?
        let movedToEnd: Bool
    }

    /// 包在這裡，主檔的 body 不用再長。
    func withManuscript(_ content: some View) -> some View {
        content
            .onChange(of: draftEdit) { old, new in watchGoal(from: old, to: new) }
            .sheet(item: $feel.openedRecap) { PolishRecapSheet(pair: $0) }
            .sensoryFeedbackIfEnabled(Token.Manuscript.landed, trigger: feel.landedCount)
            .sensoryFeedbackIfEnabled(Token.Manuscript.stamped, trigger: feel.stampCount)
    }

    // MARK: 補錄卡進去

    /// 補錄接好了。面板還蓋著就先記著，收掉才播；整理好那一下面板已經震過，這裡不再震。
    func land(_ added: Transcript, from before: String, to after: String, movedToEnd: Bool) {
        // 等著播的那幾段，位置要跟著這次插進來的字挪。
        let change = EditHistory.Change.between(before, after)
        for index in feel.landings.indices {
            feel.landings[index].range = feel.landings[index].range
                .flatMap { ManuscriptMark.shifted($0, by: change) }
        }
        let isRawOnly = added.draftText == nil || transcript.draftText == nil
        feel.landings.append(Landing(
            range: ManuscriptMark.addedRange(from: before, to: after),
            spoken: added.rawText,
            polished: isRawOnly ? nil : added.originalDraft ?? added.draftText,
            movedToEnd: movedToEnd
        ))
        guard !showsRecorder else {
            return
        }
        feel.landedCount += 1
        playLandings()
    }

    func playLandings() {
        guard let latest = feel.landings.last else {
            return
        }
        let ranges = feel.landings.compactMap(\.range)
        let movedToEnd = feel.landings.contains(where: \.movedToEnd)
        feel.landings = []
        showRecap(
            from: latest.spoken,
            to: latest.polished,
            after: movedToEnd ? Self.movedToEndNote : nil,
            otherwise: movedToEnd ? nil : Self.takenInNote
        )
        guard usesPlainEditor, !ranges.isEmpty else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Token.Manuscript.landingDelayMilliseconds))
            editorHandle.markAdded(ranges)
        }
    }

    // MARK: 這次的小結

    /// 整理、重新轉錄好了：口語稿跟 AI 剛整理好的那份比。接著錄過的篇順序對不上，不講。
    func recapPolish(of updated: Transcript) {
        guard let polished = PolishRecap.polishedText(of: updated) else {
            return
        }
        showRecap(from: updated.rawText, to: polished)
    }

    /// `note` 要先講完才輪到小結；算不出來（太長）就講 `fallback`。
    func showRecap(
        from old: String,
        to new: String?,
        after note: String? = nil,
        otherwise fallback: String? = nil
    ) {
        feel.recapTask?.cancel()
        feel.recap = nil
        if let note {
            showNote(note)
        }
        feel.recapTask = Task { @MainActor in
            var recap: PolishRecap?
            if let new {
                recap = await PolishRecap.compare(from: old, to: new)
            }
            guard !Task.isCancelled else {
                return
            }
            guard let new, let recap else {
                if let fallback {
                    showNote(fallback)
                }
                return
            }
            if note != nil {
                try? await Task.sleep(for: .seconds(Self.noteSeconds))
            }
            await present(recap, of: PolishRecapPair(old: old, new: new))
        }
    }

    private func present(_ recap: PolishRecap, of pair: PolishRecapPair) async {
        guard !Task.isCancelled else {
            return
        }
        feel.recap = recap
        feel.recapPair = pair
        // 三秒就收，讀屏的人來不及摸到；排在「剛補的」那句後面講，不打斷。
        UIAccessibility.post(
            notification: .announcement,
            argument: NSAttributedString(
                string: recap.text,
                attributes: [.accessibilitySpeechQueueAnnouncement: true]
            )
        )
        try? await Task.sleep(for: .seconds(Token.Manuscript.recapSeconds))
        guard !Task.isCancelled else {
            return
        }
        feel.recap = nil
    }

    func openRecapSource() {
        feel.recapTask?.cancel()
        feel.recap = nil
        feel.openedRecap = feel.recapPair
    }

    // MARK: 字數目標

    /// 有設目標、也有文字稿才有那一行：不打字時在弧線下面，打字時在頂上中間。
    var showsGoalBar: Bool {
        transcript.draftText != nil && transcript.goalCharacters != nil
    }

    /// 弧線走到幾成也看這個；沒設目標是 nil，弧線整條深紫。
    var goalProgress: GoalProgress? {
        guard showsGoalBar, let goal = transcript.goalCharacters else {
            return nil
        }
        return GoalProgress(count: DictationStats.countCharacters(draftEdit), goal: goal)
    }

    @ViewBuilder
    var goalBar: some View {
        if let progress = goalProgress {
            let settled = isComposing
                ? feel.countBeforeComposing ?? progress.count : progress.count
            GoalBar(
                text: Self.progress(count: progress.count, goal: progress.goal),
                menuTitle: Self.goalMenuTitle(progress.goal),
                isStamped: GoalProgress(count: settled, goal: progress.goal).isReached,
                stampCount: feel.stampCount
            ) {
                goalPicker
            }
        }
    }

    private var isComposing: Bool {
        usesPlainEditor && editorHandle.isComposing
    }

    /// 打字跨過目標那一下才跳、才震。補錄、換回舊版一口氣超過的不算，勾直接放著。
    private func watchGoal(from old: String, to new: String) {
        guard let goal = transcript.goalCharacters else {
            return
        }
        guard !isComposing else {
            if feel.countBeforeComposing == nil {
                feel.countBeforeComposing = DictationStats.countCharacters(old)
            }
            return
        }
        let counted = feel.countBeforeComposing
        if counted != nil {
            feel.countBeforeComposing = nil
        }
        // 打過勾的、不是打字改的先走，長稿不用每個字都重數。
        guard isEditing, feel.stampedGoal != goal else {
            return
        }
        let before = counted ?? DictationStats.countCharacters(old)
        guard GoalProgress.crosses(
            from: before,
            to: DictationStats.countCharacters(new),
            goal: goal
        ) else {
            return
        }
        feel.stampedGoal = goal
        feel.stampCount += 1
    }

    // MARK: 上次停在這裡

    /// 存的時候記下改到哪：跟上次存的那份比，最後一個不一樣的地方。
    var editPoint: InsertionPoint {
        InsertionPoint(
            offset: EditHistory.changeEnd(from: transcript.draftText ?? "", to: draftEdit),
            in: draftEdit
        )
    }

    /// 打開這頁只捲一次；從疊在上面的頁退回來不再捲。等推頁時編輯框排好第一版才捲得準。
    func resumeWhereLeft() {
        guard usesPlainEditor, !feel.hasResumed else {
            return
        }
        feel.hasResumed = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Self.jumpDelayMilliseconds))
            let point = transcript.lastEditPoint
            guard !isEditing,
                  let offset = ManuscriptMark.resumeOffset(of: point, in: draftEdit)
            else {
                return
            }
            editorHandle.markResume(at: offset)
        }
    }
}
