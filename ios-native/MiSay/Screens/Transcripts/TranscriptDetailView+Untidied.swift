import SwiftUI

/// 額度用完只整理好前段的篇（2026-12-25）：底下那條講後面還有多少口語稿，按「整理這篇」接著做。
extension TranscriptDetailView {
    /// 打字時、整理中都不講：打字時按了會搶走鍵盤，整理中正在做。
    var untidiedCount: Int {
        guard transcript.draftText != nil, !isTyping, !isLocked else {
            return 0
        }
        return transcript.untidiedCharacters
    }

    /// 做的時候整頁鎖著、做完換成存檔裡的，所以手上的字要先存；存不進去就不送（狀態條已經講了）。
    /// 系統的編輯框收完鍵盤才交出最後選的字，等它一下。等的時候又開始打字就不送。
    func continueTidying() {
        Task { @MainActor in
            if !usesPlainEditor {
                try? await Task.sleep(for: .milliseconds(Self.focusDelayMilliseconds))
            }
            guard !isTyping, !isLocked else {
                return
            }
            flushAutosave()
            guard !hasUnsavedDraft else {
                return
            }
            let source = transcript
            runPolish { await queue.polishOnRequest(source) }
        }
    }

    /// 伺服器有講原因的照它的講，用要按「好」才收的框；「整理這篇」還在，之後再按。
    func notePolishFailure(_ failure: OpenAIClient.Failure) {
        guard case let .server(refusal) = failure else {
            polishFailed = true
            return
        }
        repolishFailure = refusal.message
    }
}
