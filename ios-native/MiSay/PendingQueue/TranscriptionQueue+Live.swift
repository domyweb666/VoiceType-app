import Foundation

/// 邊錄邊轉（S4-1，米 11/08 放行做法 D）：錄音中每隔一陣子看一次，有段錄完了就先在手機上轉。
/// 按停止時字多半已經轉好，馬上看得到自己講了什麼；手機收進口袋也一樣，因為錄音中 App 本來就醒著。
/// 2026-12-25 錄完先問要不要留：錄音中還沒人按「留下」，所以只准用 iPhone 內建的轉錄，
/// 選了 OpenAI 就不先轉；原本錄音中先送去整理的那一步拿掉了（自己的金鑰、芋音伺服器都是），留下之後從頭整理。
extension TranscriptionQueue {
    static let liveCheckIntervalSeconds = 15

    /// 錄音面板開始錄之後叫。`liveURL` 是正在寫的錄音檔；停止後它會用同一個檔名搬進待轉錄。
    func startLive(recordingAt liveURL: URL) {
        // 上一段沒收乾淨（例如面板不是按停止關掉的）：先停掉，不讓兩輪同時讀。
        liveRun?.cancel()
        liveRun = nil
        guard let pendingDirectory = try? pending.directoryURL() else {
            return
        }
        let finalURL = pendingDirectory.appending(path: liveURL.lastPathComponent)
        DiagnosticLog.shared.record("邊錄邊轉開始")
        liveRun = Task { [weak self] in
            // 錄音檔搬走或不見了（停止、被撿回）就收工。
            while !Task.isCancelled, FileManager.default.fileExists(atPath: liveURL.path) {
                try? await Task.sleep(for: .seconds(Self.liveCheckIntervalSeconds))
                guard !Task.isCancelled else {
                    continue
                }
                await self?.runLiveRound(ofLive: liveURL, progressAt: finalURL)
            }
        }
    }

    /// 一輪：把錄完的段轉好。引擎寫死成手機內建，這條路不可能把聲音送出去。每一輪重讀設定。
    func runLiveRound(ofLive liveURL: URL, progressAt finalURL: URL) async {
        guard settings.transcriptionEngine == .appleOnDevice else {
            return
        }
        let job = RecordingTranscriptionJob(
            transcriber: transcriber,
            vocabulary: settings.vocabulary,
            engine: .appleOnDevice
        )
        await job.transcribeFinishedSegments(ofLive: liveURL, progressAt: finalURL)
    }

    /// 按停止、錄音檔搬進待轉錄之前叫。手上那段直接取消，不讓使用者等它；停止後整理流水會補送那一段。
    func finishLive() async {
        guard let run = liveRun else {
            return
        }
        liveRun = nil
        run.cancel()
        await run.value
        DiagnosticLog.shared.record("邊錄邊轉停下")
    }

    /// 潤飾好的塊記下用哪個模型、哪種潤飾，對不上就不沿用（重新轉錄、舊版錄音中先潤飾好的）。
    /// 伺服器自己挑模型，手機上的模型換版不能讓扣過點的塊作廢，所以那條不記模型。
    var polishSettingsKey: String {
        guard polisher.currentRoute == .ownKey else {
            return "server|\(settings.polishStyle.rawValue)"
        }
        return "\(settings.polishModel)|\(settings.polishStyle.rawValue)"
    }
}
