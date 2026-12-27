import SwiftUI

/// 各狀態的內容：標題（`sky`）、內容（`ground`，兩塊都是給人看）和托盤（給人按）。
/// 主要動作金棕膠囊、其他文字鈕深金（使用規則第 2、11 條）。失敗的原因用狀態條講（使用規則第 13 條）。
extension RecordingResultView {
    /// 字存好了、可以走了的兩種結局：首頁弧頂打勾。
    var isDone: Bool {
        switch status {
        case .finished, .keptRaw:
            true
        default:
            false
        }
    }

    @ViewBuilder
    var sky: some View {
        switch status {
        case .processing:
            processingHeader
        case .noAPIKey:
            failedLead("錄音收好了，在待轉錄。")
        case .transcriptionFailed:
            failedLead("錄音還在待轉錄，沒有被扣款。")
        case .storageFailed:
            // 這時已經轉好、已經扣款，所以不說「沒有被扣款」。
            failedLead("錄音還在待轉錄。")
        case .progressUnreadable:
            failedLead("轉錄進度一時讀不到，錄音還在。")
        case .polishFailed, .draftNotSaved, .recordingNotDeleted:
            failedLead(nil)
        case let .finished(_, isCopied):
            finishedHeader(isCopied: isCopied)
        case .keptRaw:
            keptRawHeader
        case let .outOfAllowance(_, shortage):
            shortageHeader(shortage)
        }
    }

    @ViewBuilder
    var ground: some View {
        switch status {
        case .processing:
            progressCard
        case .noAPIKey:
            EmptyView()
        case let .transcriptionFailed(reason):
            failedReason(reason)
        case .storageFailed:
            failedReason("口語稿存不進去，再試一次。")
        case .progressUnreadable:
            failedReason("等一下再按重試。")
        case .polishFailed:
            failedReason("口語稿已經存好，潤飾沒有成功。")
        case .draftNotSaved:
            failedReason("口語稿已經存好，文字稿存不進去。再試一次會重新潤飾。")
        case .recordingNotDeleted:
            failedReason(
                "口語稿已經存好，但錄音檔刪不掉，還在待轉錄。到待轉錄把它刪掉，不然會再整理一次。"
            )
        case let .finished(transcript, _):
            finishedContent(transcript)
        case let .keptRaw(transcript):
            keptRawContent(transcript)
        case let .outOfAllowance(transcript, shortage):
            shortageContent(transcript, shortage)
        }
    }

    @ViewBuilder
    var tray: some View {
        switch status {
        case .processing:
            Button("收起來") { close() }
                .buttonStyle(TextButtonStyle())
        case .noAPIKey:
            noAPIKeyTray
        case .transcriptionFailed, .storageFailed, .progressUnreadable:
            retryTray
        case let .polishFailed(transcript), let .draftNotSaved(transcript):
            polishFailedTray(transcript)
        case let .recordingNotDeleted(transcript):
            recordingNotDeletedTray(transcript)
        case let .finished(transcript, _):
            finishedTray(transcript)
        case let .keptRaw(transcript):
            keptRawTray(transcript)
        case let .outOfAllowance(transcript, shortage):
            shortageTray(transcript, shortage)
        }
    }
}
