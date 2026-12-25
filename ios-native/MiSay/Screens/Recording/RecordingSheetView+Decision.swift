import SwiftUI

/// 錄完先問要不要留（2026-12-25）：面板從哪一步開始、按了「不要」或「先放著」之後交代給底下那頁的事。
extension RecordingSheetView {
    /// 面板一打開做什麼。
    enum Start: Equatable {
        case record
        /// 復原剛丟掉的那段，回到「這段要留嗎？」。
        case decide(URL)
        /// 從「還沒決定的錄音」按了整理，已經記成留下。
        case process(URL)
    }

    /// 這段沒有留下來整理：丟掉了，或先放著。
    struct SetAside: Equatable {
        enum Kind: Equatable {
            case dropped
            case later
        }

        let kind: Kind
        let recording: PendingRecordings.Recording
    }

    static let undoFailed = "沒復原成，錄音還在垃圾桶，到文字稿最下面放得回來。"

    static func droppedText(seconds: Double) -> String {
        "已丟掉剛剛那段 \(formatSpoken(seconds))"
    }

    /// 從清單按整理的是以前錄的，`recorder` 記得的是最近那一段，不能拿來講。
    var gapsOfThisRecording: CaptureWatch.Gaps {
        if case .process = start {
            return CaptureWatch.Gaps()
        }
        return recorder.lastGaps
    }

    func decisionContent(_ url: URL) -> some View {
        RecordingDecisionView(
            queue: queue,
            recordingURL: url,
            captureGaps: recorder.lastGaps,
            isInline: isInline,
            onKept: { phase = .processing(url) },
            onSetAside: { setAside in
                onSetAside(setAside)
                close()
            }
        )
    }
}
