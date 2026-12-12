import AVFoundation

/// 方塊 M1：開始錄與每次接回都走這裡開音訊工作階段。
enum RecordingAudioSession {
    /// 人聲處理要輸入、輸出兩端一起開（WWDC19 510），`.record` 只有輸入端；文件沒寫 `.record` 行不行，
    /// 保守起見開著時改用 `.playAndRecord`。關著照舊 `.record`。
    static func activate(usesVoiceProcessing: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        let category: AVAudioSession.Category = usesVoiceProcessing ? .playAndRecord : .record
        do {
            try session.setCategory(category, mode: .default)
            // 來電顯示是橫幅時，只有接起來才打斷。設不成功也照錄，只是來電會斷一下。
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            try session.setActive(true)
        } catch {
            DiagnosticLog.shared.record("音訊工作階段開不起來 \((error as NSError).code)")
            throw Recorder.Failure.audioSessionFailed
        }
    }

    /// 關不掉不影響任何已經寫好的檔，所以不當錯誤。
    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
