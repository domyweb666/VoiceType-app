import AVFoundation

/// 方塊 M1：開始錄與每次接回都走這裡開音訊工作階段。
enum RecordingAudioSession {
    /// 這段錄音開始時定好的收音選擇，接回沿用同一份。
    struct Choice: Equatable {
        var usesVoiceProcessing = false
        var usesAirPodsHighQuality = false
    }

    /// 交給 `setCategory` 的類別與選項。
    struct Setup: Equatable {
        let category: AVAudioSession.Category
        let options: AVAudioSession.CategoryOptions

        var allowsBluetooth: Bool {
            options.contains(.allowBluetoothHFP)
        }
    }

    /// 人聲處理要輸入、輸出兩端一起開（WWDC19 510），`.record` 只有輸入端；文件沒寫 `.record` 行不行，
    /// 保守起見開著時改用 `.playAndRecord`。關著照舊 `.record`。
    /// AirPods 高音質只能配 `.default` 模式；跟 `allowBluetoothHFP` 一起設，
    /// 耳機不支援高音質時 Apple 會改走通話音質（文件寫的備援）。
    /// 只開人聲處理時照舊帶藍牙通話，耳機的麥克風收得到（2026-12-10 起的行為，2026-12-22 合併時保留）。
    static func setup(for choice: Choice) -> Setup {
        let category = choice.usesVoiceProcessing ? AVAudioSession.Category.playAndRecord : .record
        if choice.usesAirPodsHighQuality {
            return Setup(
                category: category,
                options: [.allowBluetoothHFP, .bluetoothHighQualityRecording]
            )
        }
        return Setup(
            category: category,
            options: choice.usesVoiceProcessing ? [.allowBluetoothHFP] : []
        )
    }

    static func activate(_ choice: Choice) throws {
        let session = AVAudioSession.sharedInstance()
        let sessionSetup = setup(for: choice)
        do {
            try applyCategory(sessionSetup, to: session)
            // 來電顯示是橫幅時，只有接起來才打斷。設不成功也照錄，只是來電會斷一下。
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            try session.setActive(true)
        } catch {
            DiagnosticLog.shared.record("音訊工作階段開不起來 \((error as NSError).code)")
            throw Recorder.Failure.audioSessionFailed
        }
        recordInput(of: session, choice: choice)
    }

    /// 文件沒寫高音質能不能配 `.record`；帶藍牙設不起來就改不帶藍牙再設一次，照舊錄 iPhone 麥克風，
    /// 不讓這個開關害整段錄不起來。不帶藍牙也設不起來才往上拋。
    private static func applyCategory(_ setup: Setup, to session: AVAudioSession) throws {
        do {
            try session.setCategory(setup.category, mode: .default, options: setup.options)
        } catch {
            guard setup.allowsBluetooth else {
                throw error
            }
            DiagnosticLog.shared.record(
                "藍牙收音設不起來 \((error as NSError).code)，這段改用 iPhone 麥克風"
            )
            try session.setCategory(setup.category, mode: .default, options: [])
        }
    }

    /// 只記埠的類型，不記名稱：AirPods 的名稱常帶本人名字，診斷紀錄會被匯出。
    private static func recordInput(of session: AVAudioSession, choice: Choice) {
        let input = session.currentRoute.inputs.first
        let portType = input?.portType.rawValue ?? "沒有輸入"
        guard choice.usesAirPodsHighQuality else {
            DiagnosticLog.shared.record("輸入 \(portType)，AirPods 高音質沒要")
            return
        }
        let voiceProcessing = choice.usesVoiceProcessing ? "開" : "關"
        guard let capability = input?.bluetoothMicrophoneExtension?.highQualityRecording else {
            DiagnosticLog.shared.record(
                "輸入 \(portType)，AirPods 高音質有要、這個輸入沒有，人聲處理\(voiceProcessing)"
            )
            return
        }
        DiagnosticLog.shared.record(
            "輸入 \(portType)，AirPods 高音質有要、支援 \(capability.isSupported)、"
                + "開著 \(capability.isEnabled)，人聲處理\(voiceProcessing)"
        )
    }

    /// 關不掉不影響任何已經寫好的檔，所以不當錯誤。
    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
