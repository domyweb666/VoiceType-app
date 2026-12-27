import SwiftUI

/// 錄音面板的後半段（片 D6）：按了「留下」之後的整理中、完成、失敗、沒金鑰、潤飾失敗。文案照 06-首次體驗「錄音面板」。
/// 整理跑在不跟畫面綁的 Task 裡：按「收起來」收起面板，流水照樣在背景跑完；錄音檔在口語稿存好前都在待轉錄。
/// 2026-11-07 統一風格：完成面板多三行文字稿預覽；純判斷搬到 `RecordingResultView+Status.swift`。
/// 2026-12-27 米：「用 E 地平線」：首頁上整理中圓在低處、弧線當進度，其他結局圓升高；半頁面板維持原樣。
struct RecordingResultView: View {
    enum Status: Equatable {
        case processing
        case noAPIKey
        case transcriptionFailed(reason: String)
        case storageFailed
        case progressUnreadable
        case polishFailed(Transcript)
        /// 潤飾好了但文字稿存不進去：再按一次會重新潤飾、再算一次錢，所以跟潤飾失敗分開講。
        case draftNotSaved(Transcript)
        case recordingNotDeleted(Transcript)
        case finished(Transcript, isCopied: Bool)
        /// 沒同意把文字送給 Claude：口語稿存好了，這樣也是做完（`+KeptRaw`）。
        case keptRaw(Transcript)
        /// 點數或免費字數不夠：沒整理的先留口語稿（`+Shortage`）。
        case outOfAllowance(Transcript, TidyShortage)
    }

    /// 完成面板預覽幾行（03-線框）。
    static let previewLines = 3

    let queue: TranscriptionQueue
    let recordingURL: URL
    let captureGaps: CaptureWatch.Gaps
    let onOpenTranscript: (Transcript) -> Void
    /// Y4：在編輯頁上錄的，字要回到這一篇。有值就不給「打開這篇」：人就在那一頁，不換頁。
    var returningTo: UUID?
    /// 首頁原地版（2026-11-26）收起來時叫它；nil 是半頁面板，用系統的 dismiss。
    var onClose: (() -> Void)?

    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 在首頁上才有：照地平線排。
    @Environment(\.horizon) var horizon
    @State var status = Status.processing
    @State private var hasStarted = false
    @State var isShown = true
    @State var consentRequest: AIConsentRequest?
    @State var plusRequest: PlusDeskRequest?
    /// 整理中進度條要畫幾格（這段錄音切成幾段）。
    @State var segmentTotal = 1
    /// 重送整理的是哪一篇：那時流水報的是文稿 id，不是錄音檔名。
    @State var polishingID: UUID?
    /// 首頁弧線走到哪，只往前走；重試時從頭來。
    @State var shownProgress: RecordingProgress?

    var body: some View {
        ZStack {
            if let horizon, status == .processing {
                horizonProcessing(horizon)
            } else {
                RecordingTrayLayout(isDone: isDone) {
                    sky
                } ground: {
                    ground
                } tray: {
                    tray
                }
            }
        }
        .animation(horizon == nil ? nil : Token.Horizon.swap(reduceMotion), value: status)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sensoryFeedbackIfEnabled(trigger: status) { _, new in
            Self.feedback(for: new)
        }
        .aiConsentPrompt($consentRequest)
        .plusDesk($plusRequest)
        .onAppear {
            guard !hasStarted else {
                return
            }
            hasStarted = true
            process()
        }
        // 原地版切到別的分頁再回來會再出現一次：看得到就照常複製、照常收。
        .onAppear { isShown = true }
        .onDisappear { isShown = false }
        // 進到潤飾時 activity 就不再帶段數，先記住切成幾段，進度條才不會從三格變一格。
        .onChange(of: queue.activity, initial: true) { _, activity in
            let name = recordingURL.lastPathComponent
            if let total = Self.segmentCount(for: activity, recording: name) {
                segmentTotal = total
            }
        }
    }

    /// 收起來：原地版回到待機，半頁面板收下去。
    /// 先記下沒有畫面了：收起來的動畫還沒跑完就轉好，也不會再問同意。
    func close() {
        isShown = false
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }

    func process() {
        shownProgress = nil
        status = .processing
        Task { @MainActor in
            let outcome = await queue.process(recordingAt: recordingURL)
            finish(outcome)
        }
    }

    func retryPolish(_ transcript: Transcript) {
        // 口語稿已經有了，弧線從轉好的地方接著走。
        shownProgress = RecordingProgress(
            cells: Array(repeating: .done, count: segmentTotal),
            segment: nil,
            isPolishing: true
        )
        status = .processing
        polishingID = transcript.id
        Task { @MainActor in
            let outcome = await queue.polishOnRequest(transcript)
            finish(outcome)
        }
    }

    private func finish(_ outcome: TranscriptionQueue.Outcome?) {
        markCostNoticeSeen(after: outcome)
        switch outcome {
        case let .awaitingConsent(transcript):
            keepRaw(transcript)
        case let .outOfAllowance(transcript, shortage):
            showShortage(shortage, for: transcript)
        default:
            apply(outcome)
        }
    }

    /// 費用說明 2026-12-20 併進同意那張頁，這裡只剩「錄過音了」的記號，更新提示還在看它。
    /// Apple 本機沒轉出來時不算。
    private func markCostNoticeSeen(after outcome: TranscriptionQueue.Outcome?) {
        guard let outcome, outcome != .noAPIKey, outcome != .progressUnreadable else {
            return
        }
        if case .onDeviceTranscriptionFailed = outcome {
            return
        }
        AppSettings.shared.hasSeenCostNotice = true
    }

    private func apply(_ outcome: TranscriptionQueue.Outcome?) {
        switch outcome {
        case nil, .awaitingConsent, .outOfAllowance, .alreadyCombined, .notKept:
            // 背景那一輪已經在整理這一筆，交給它；面板收起，好了會出現在文字稿。
            // 沒有留下的記號（一時讀不到）：什麼都沒送，錄音在「還沒決定」裡，收起來就看得到。
            // 等同意、額度不夠的在 `finish` 就接走了，重新轉錄不在面板做，這三個走不到這裡。
            close()
        case .noAPIKey:
            status = .noAPIKey
        case let .transcriptionFailed(failure):
            status = Self.failedStatus(for: failure)
        case let .onDeviceTranscriptionFailed(failure):
            status = .transcriptionFailed(reason: Self.reason(for: failure))
        case .storageFailed, .progressUnreadable:
            status = outcome == .progressUnreadable ? .progressUnreadable : .storageFailed
        case .recordingUnreadable:
            status = .transcriptionFailed(reason: "這段錄音讀不出來，再試一次。")
        case let .recordingNotDeleted(transcript):
            status = .recordingNotDeleted(transcript)
        case let .polishFailed(transcript, _):
            status = .polishFailed(transcript)
        case let .draftNotSaved(transcript):
            status = .draftNotSaved(transcript)
        case let .finished(transcript):
            status = .finished(transcript, isCopied: copyIfWanted(transcript))
            dismissIfReturned(transcript)
        }
    }

    /// 字已經回到底下那一頁，面板自己收；中間斷過的要留著給人看。
    func dismissIfReturned(_ transcript: Transcript) {
        if transcript.id == returningTo, captureGaps.times == 0, isShown {
            close()
        }
    }

    /// 面板已經收起（按了「收起來」）就不動剪貼簿：使用者可能正在別處複製東西。
    /// 在編輯頁上錄的也不動：人還在寫，整篇還沒要拿走。
    /// 先放著、之後才從錄音頁留下的補錄也一樣，已經接回原篇了。
    private func copyIfWanted(_ transcript: Transcript) -> Bool {
        let isMergedBack = queue.mergedAppends.values.contains(transcript.id)
        guard isShown, returningTo == nil, !isMergedBack, AppSettings.shared.autoCopy else {
            return false
        }
        DraftPasteboard.copy(transcript.displayText)
        return true
    }
}

/// 幾個結局共用的字。
extension RecordingResultView {
    /// 大標：首頁原地版照 B 版用大標；半頁面板只有半個螢幕高，小一級。
    var titleFont: Font {
        onClose == nil ? Token.Fonts.sectionTitle : Token.Fonts.largeTitle
    }

    /// 錄音中途斷過的那一行（B4），每個結局都放在大標下面。
    @ViewBuilder
    var gapLine: some View {
        if let gapText = RecordingSheetView.gapText(for: captureGaps) {
            Text(gapText)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textSecondary)
        }
    }

    func message(_ text: String) -> some View {
        Text(text)
            .font(Token.Fonts.secondary)
            .foregroundStyle(Token.Colors.textPrimary)
    }
}
