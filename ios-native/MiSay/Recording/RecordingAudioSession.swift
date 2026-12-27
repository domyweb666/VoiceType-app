import AVFoundation

/// 方塊 M1：開始錄與每次接回都走這裡開音訊工作階段。
enum RecordingAudioSession {
    /// 沒開 AirPods 就不帶藍牙，只收 iPhone 麥克風。高音質只能配 `.default` 模式；跟 `allowBluetoothHFP`
    /// 一起設，耳機不支援高音質時 Apple 會改走通話音質（文件寫的備援）。
    /// 2026-12-22 米：錄音是拿來轉文字、不是拿來聽的，降噪（人聲處理）拿掉。
    static func options(usesAirPods: Bool) -> AVAudioSession.CategoryOptions {
        usesAirPods ? [.allowBluetoothHFP, .bluetoothHighQualityRecording] : []
    }

    static func activate(usesAirPods: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        do {
            try applyCategory(usesAirPods: usesAirPods, to: session)
            // 來電顯示是橫幅時，只有接起來才打斷。設不成功也照錄，只是來電會斷一下。
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            try session.setActive(true)
        } catch {
            DiagnosticLog.shared.record("音訊工作階段開不起來 \((error as NSError).code)")
            throw Recorder.Failure.audioSessionFailed
        }
        recordInput(of: session, usesAirPods: usesAirPods)
    }

    /// 文件沒寫高音質能不能配 `.record`；帶藍牙設不起來就改不帶藍牙再設一次，照舊錄 iPhone 麥克風，
    /// 不讓這個開關害整段錄不起來。不帶藍牙也設不起來才往上拋。
    private static func applyCategory(usesAirPods: Bool, to session: AVAudioSession) throws {
        do {
            try session.setCategory(
                .record,
                mode: .default,
                options: options(usesAirPods: usesAirPods)
            )
        } catch {
            guard usesAirPods else {
                throw error
            }
            DiagnosticLog.shared.record(
                "AirPods 高音質設不起來 \((error as NSError).code)，這段改用 iPhone 麥克風"
            )
            try session.setCategory(.record, mode: .default, options: [])
        }
    }

    /// 只記埠的類型，不記名稱：AirPods 的名稱常帶本人名字，診斷紀錄會被匯出。
    private static func recordInput(of session: AVAudioSession, usesAirPods: Bool) {
        let input = session.currentRoute.inputs.first
        let portType = input?.portType.rawValue ?? "沒有輸入"
        guard usesAirPods else {
            DiagnosticLog.shared.record("輸入 \(portType)，AirPods 高音質沒要")
            return
        }
        guard let capability = input?.bluetoothMicrophoneExtension?.highQualityRecording else {
            DiagnosticLog.shared.record("輸入 \(portType)，AirPods 高音質有要、這個輸入沒有")
            return
        }
        DiagnosticLog.shared.record(
            "輸入 \(portType)，AirPods 高音質有要、支援 \(capability.isSupported)、"
                + "開著 \(capability.isEnabled)"
        )
    }

    /// 關不掉不影響任何已經寫好的檔，所以不當錯誤。
    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// 重播停了才叫。錄音開始時會把類別換成 `.record`（`activate`），所以類別還是播放才關，
    /// 重播到一半開錄、播放的那頁晚一步才收掉，也不會關到錄音的。
    static func deactivateAfterPlayback() {
        if canDeactivateAfterPlayback(AVAudioSession.sharedInstance().category) {
            deactivate()
        }
    }

    static func canDeactivateAfterPlayback(_ category: AVAudioSession.Category) -> Bool {
        category == .playback
    }
}
