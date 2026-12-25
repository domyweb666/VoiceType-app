import SwiftUI

/// 編輯框的「改這段」（W4；2026-11-24 加「自己講怎麼改」）。拆檔：`DraftEditor` 主型別快到 200 行。
/// 送出與切段落在 `PassagePreviewSheet.Request`，兩種編輯框共用。
@available(iOS 18, *)
extension DraftEditor {
    var passageMenu: some View {
        PassageRewriteMenu(passage: selectedPassage) { kind, points in
            start(kind, points: points)
        } onPlans: {
            askForPlus()
        }
        .disabled(selectedRange == nil)
    }

    /// 只認一段連續的選取；沒選、只放了游標、選了好幾段都不算。
    private var selectedRange: Range<String.Index>? {
        guard let selection, case let .selection(range) = selection.indices, !range.isEmpty,
              range.upperBound <= text.endIndex
        else {
            return nil
        }
        return range
    }

    /// 送出去會是哪幾個字，點數照它算。
    private var selectedPassage: String? {
        selectedRange.map { String(text[$0]) }
    }

    /// 免費版開付費頁。先記下選了哪一段，關掉再選回來。
    private func askForPlus() {
        selectionBeforePlus = selectionOffsets
        plusRequest = .plans
    }

    func restoreSelectionAfterPlus() {
        guard let offsets = selectionBeforePlus else {
            return
        }
        selectionBeforePlus = nil
        select(offsets)
    }

    /// 「自己講怎麼改」先問要求，打好按了才送；其他的直接送。
    private func start(_ kind: PassageRewriteKind, points: Int?) {
        guard let range = selectedRange else {
            return
        }
        let offset = text.distance(from: text.startIndex, to: range.lowerBound)
        let length = text.distance(from: range.lowerBound, to: range.upperBound)
        let built = PassagePreviewSheet.Request(
            kind: kind,
            in: text,
            offset: offset,
            length: length
        )
        // 自己講怎麼改的在那張頁上按送出才問；太長的只講原因、不送，不用問。
        guard kind != .custom, let built, !built.isTooLong else {
            request = built
            return
        }
        AIConsentRequest.ask(in: $consentRequest) {
            request = built
            send(nil, points: points)
        }
    }

    func send(_ instruction: String?, points: Int?) {
        guard let current = request, !current.isTooLong, !current.isRunning else {
            return
        }
        request?.begin()
        task = Task { @MainActor in
            await run(current, instruction: instruction, points: points)
        }
    }

    /// 回來時這頁已經關了或換了另一次請求，就不寫：按了「不要」或拉下去，也不跳訊息（詞彙表語氣規則）。
    private func run(
        _ sent: PassagePreviewSheet.Request,
        instruction: String?,
        points: Int?
    ) async {
        do {
            let result = try await sent.rewritten(instruction: instruction, points: points)
            guard !Task.isCancelled, request?.id == sent.id else {
                return
            }
            request?.finish(result: result)
        } catch {
            guard !Task.isCancelled, request?.id == sent.id else {
                return
            }
            request?.finish(failure: TranscriptDetailView.rewriteFailureMessage(error))
        }
    }

    /// 等的時候字可能被改過：照第幾個字找回原本那段，對不上就找它在哪，找不到不換，說一聲。
    func apply() {
        guard let current = request, let result = current.result else {
            return
        }
        guard let replaced = PassageContext.replacing(
            current.original,
            at: current.offset,
            with: result,
            in: text
        ) else {
            request?.finish(failure: PassagePreviewSheet.Request.movedNote)
            return
        }
        text = replaced
        selection = nil
        request = nil
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
