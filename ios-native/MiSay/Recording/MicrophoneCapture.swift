import AVFoundation
import Foundation

/// 方塊 M1 的收音：麥克風 → 16 kHz Int16 → 同一個 WAV 檔。一段錄音一個實例，中間可以接回很多次。
/// 每次 `connect()` 都整組新建（新引擎、新接頭）：接回時硬體格式可能變了，
/// 舊接頭也可能接回了卻沒聲音（Apple 論壇 thread 805735）。
final class MicrophoneCapture {
    /// 轉換器輸出緩衝多留幾個 frame，取樣率換算有小數時不會不夠。
    private static let converterHeadroomFrames: AVAudioFrameCount = 16

    let url: URL
    /// 這段錄音要不要開人聲處理（設定「錄音降噪」）。開始錄時定好，接回沿用；錄音中改設定不影響這段。
    let usesVoiceProcessing: Bool
    /// 在收音執行緒叫：音量 0 到 1、寫到目前的秒數。
    private let onSamples: (Double, Double) -> Void
    /// 在主執行緒叫：引擎因為硬體變動自己停了。
    private let onEngineStopped: () -> Void
    private let targetFormat: AVAudioFormat

    /// 下面三個收音執行緒與主執行緒都會碰，一律在鎖裡。
    private let lock = NSLock()
    private var writer: WAVFileWriter
    private var converter: AVAudioConverter?
    private var isWriteFailed = false

    private var engine: AVAudioEngine?
    private var configurationObserver: NSObjectProtocol?
    /// 下面三個只在主執行緒碰。現在這個引擎有沒有真的開成人聲處理。
    private var isVoiceProcessingActive = false
    /// 開了人聲處理接不上、或一接上就停：這段剩下的都不開，錄音不能因為它斷掉。
    private var isVoiceProcessingDropped = false
    private var connectedAt = Date.distantPast

    /// 建新檔。還沒開始收音，要收音叫 `connect()`。
    init(
        creatingAt url: URL,
        usesVoiceProcessing: Bool = false,
        onSamples: @escaping (Double, Double) -> Void,
        onEngineStopped: @escaping () -> Void
    ) throws {
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Double(WAVFileWriter.sampleRate),
            channels: AVAudioChannelCount(WAVFileWriter.channelCount),
            interleaved: true
        ) else {
            throw Recorder.Failure.inputUnavailable
        }
        targetFormat = format
        self.url = url
        self.usesVoiceProcessing = usesVoiceProcessing
        self.onSamples = onSamples
        self.onEngineStopped = onEngineStopped
        do {
            writer = try WAVFileWriter(creatingAt: url)
        } catch {
            throw Recorder.Failure.fileFailed
        }
    }

    /// 寫到現在的資料量；`Recorder` 用它判斷錄音有沒有在動。
    var writtenByteCount: UInt32 {
        lock.withLock { writer.dataByteCount }
    }

    /// 寫不進去（多半是空間滿了）。接回時歸零。
    var hasWriteFailure: Bool {
        lock.withLock { isWriteFailed }
    }

    /// 整組新建再開始收音；已經接著的會先拆掉。音訊工作階段要先開好。
    func connect() throws {
        disconnect()
        lock.withLock {
            isWriteFailed = false
            // 舊轉換器可能已經壞了（音訊服務重置之後）；每次接回都換新的。
            converter = nil
        }
        do {
            try startEngine()
        } catch {
            guard isVoiceProcessingActive else {
                throw error
            }
            // 不開也接不上就不是人聲處理的錯（例如通話中），下次接回照樣開。
            isVoiceProcessingDropped = true
            do {
                try startEngine()
            } catch {
                isVoiceProcessingDropped = false
                throw error
            }
            DiagnosticLog.shared.record("開了人聲處理接不上，這段改回不開")
        }
    }

    /// 人聲處理要在引擎停著時設，設了輸入格式會變（WWDC19 510、Apple 論壇 thread 802904），
    /// 所以新建引擎後先設，再讀格式、裝接頭、開始。
    private func startEngine() throws {
        let newEngine = AVAudioEngine()
        let input = newEngine.inputNode
        let wantsVoiceProcessing = usesVoiceProcessing && !isVoiceProcessingDropped
        isVoiceProcessingActive = wantsVoiceProcessing && Self.enableVoiceProcessing(on: input)
        // 通話中或沒有麥克風時格式是 0；這時裝接頭會丟 Objective-C 例外，整個 App 當掉，先擋。
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw Recorder.Failure.inputUnavailable
        }
        let bufferSize = AVAudioFrameCount(inputFormat.sampleRate / Recorder.levelsPerSecond)
        let tap: AVAudioNodeTapBlock = { [weak self] buffer, _ in
            self?.handle(buffer)
        }
        // 沒開人聲處理時 format 傳 nil：用接頭當下的格式，硬體剛好在換也不會因為對不上當掉。
        // 開了要單聲道：人聲處理的輸入可能是 5 聲道，交給引擎自己轉成單聲道才有聲音（Apple 論壇 thread 771530）。
        let tapFormat = isVoiceProcessingActive ? Self.monoFormat(matching: inputFormat) : nil
        input.installTap(onBus: 0, bufferSize: bufferSize, format: tapFormat, block: tap)
        do {
            try newEngine.start()
        } catch {
            input.removeTap(onBus: 0)
            DiagnosticLog.shared.record("引擎開不起來 \((error as NSError).code)")
            throw Recorder.Failure.inputUnavailable
        }
        engine = newEngine
        connectedAt = Date()
        observeConfigurationChange(of: newEngine)
        let channelCount = inputFormat.channelCount
        let voiceProcessing = isVoiceProcessingActive ? "開" : "關"
        DiagnosticLog.shared.record(
            "收音接上 \(Int(inputFormat.sampleRate)) Hz \(channelCount) 聲道，人聲處理\(voiceProcessing)"
        )
    }

    /// 停收音、拆接頭。檔案還開著，可以再 `connect()`。
    func disconnect() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
        configurationObserver = nil
        guard let engine else {
            return
        }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
    }

    /// 停收音、補檔頭。之後這個實例不能再用。
    func finish() throws {
        disconnect()
        do {
            try lock.withLock { try writer.finish() }
        } catch {
            throw Recorder.Failure.fileFailed
        }
    }

    /// 起不來時把空檔丟掉（它從沒裝過資料，刪了不違反「存好才准刪」）。
    func discardEmptyFile() {
        disconnect()
        // 刪不掉只是留一個空檔，重開時撿回會把它丟掉。
        try? FileManager.default.removeItem(at: url)
    }

    /// 在收音執行緒跑：轉成 16 kHz Int16、落地、算音量。不是 private：單元測試直接餵不同格式的聲音。
    func handle(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        // 超過兩聲道先只留第一聲道：轉換器轉多聲道會整段沒聲音（Apple 論壇 thread 771530）。
        let isUnusualLayout = buffer.format.channelCount > Self.maxConverterChannels
        guard let source = isUnusualLayout ? Self.firstChannel(of: buffer) : buffer else {
            return
        }
        // 轉不過去丟這一段；一直轉不過去檔案就不會長，`Recorder` 會當成卡住處理。
        guard let converted = convert(source), let channels = converted.int16ChannelData else {
            return
        }
        let samples = UnsafeBufferPointer(start: channels[0], count: Int(converted.frameLength))
        do {
            try writer.append(pcm: Data(buffer: samples))
        } catch {
            isWriteFailed = true
        }
        onSamples(Self.level(of: samples), writer.elapsedSeconds)
    }

    /// 格式變了就換新的轉換器，檔案永遠是同一個 16 kHz 單聲道。
    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: targetFormat)
        }
        guard let converter else {
            return nil
        }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let frames = AVAudioFrameCount(Double(buffer.frameLength) * ratio)
        let capacity = frames + Self.converterHeadroomFrames
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return nil
        }
        var consumed = false
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }
        return status == .error ? nil : output
    }

    /// queue 傳 nil、再丟回主執行緒：Apple 文件說不能在這個通知的處理裡拆引擎，會死結。
    private func observeConfigurationChange(of observed: AVAudioEngine) {
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: observed,
            queue: nil
        ) { [weak self, weak observed] _ in
            DispatchQueue.main.async { [weak self, weak observed] in
                self?.handleConfigurationChange(of: observed)
            }
        }
    }

    /// 排隊期間可能已經換了新引擎；舊引擎的通知不算。
    private func handleConfigurationChange(of changed: AVAudioEngine?) {
        guard let changed, changed === engine else {
            return
        }
        if isVoiceProcessingActive, changed.isRunning {
            // 開人聲處理本身會觸發設定變動（論壇 thread 802904）。Apple 文件說硬體真的變了引擎會先停再發通知；
            // 還在跑就是自己開人聲處理那一次，不接回，免得一直重接。真的沒聲音由每秒檢查抓卡住。
            DiagnosticLog.shared.record("人聲處理的設定變動，引擎還在跑，不接回")
            return
        }
        let secondsSinceConnected = Date().timeIntervalSince(connectedAt)
        if isVoiceProcessingActive, secondsSinceConnected < CaptureWatch.bounceLimitSeconds {
            DiagnosticLog.shared.record("人聲處理一接上就停，這段改回不開")
            isVoiceProcessingDropped = true
        }
        onEngineStopped()
    }
}
