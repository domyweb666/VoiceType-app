import AVFoundation

/// 方塊 M1：開始錄與每次接回都走這裡開音訊工作階段。
enum RecordingAudioSession {
    /// 降噪（語音處理）要錄放兩用的工作階段才接得上；藍牙耳機的麥克風照舊收得到。
    static func activate(reducesNoise: Bool = false) throws {
        let session = AVAudioSession.sharedInstance()
        do {
            if reducesNoise {
                try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth])
            } else {
                try session.setCategory(.record, mode: .default)
            }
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
