import AVFoundation

/// 收音緩衝的純計算（只留第一聲道、算音量）與開人聲處理（設定「降低背景噪音」）。
/// 從 `MicrophoneCapture.swift` 拆出來，讓型別本體留在 200 行內。
extension MicrophoneCapture {
    /// RMS 到這個值就當講話很大聲（柱子頂到底）。手感參數表沒給，標「待調」。
    private static let loudSpeechRMS = 0.25
    /// 轉換器只交給它單聲道或雙聲道；再多它可能轉出整段沒聲音（Apple 論壇 thread 771530）。
    static let maxConverterChannels: AVAudioChannelCount = 2

    /// 只留第一聲道，取樣率與樣本格式不變。認不得的樣本格式回 nil，這一段丟掉。
    static func firstChannel(of buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let format = buffer.format
        guard let monoFormat = AVAudioFormat(
            commonFormat: format.commonFormat,
            sampleRate: format.sampleRate,
            channels: 1,
            interleaved: false
        ) else {
            return nil
        }
        let frameLength = buffer.frameLength
        guard let mono = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: frameLength) else {
            return nil
        }
        mono.frameLength = frameLength
        return copyFirstChannel(of: buffer, into: mono) ? mono : nil
    }

    /// RMS 換成 0 到 1；到 loudSpeechRMS 就截掉，柱子才不會老是貼頂或貼底。
    static func level(of samples: UnsafeBufferPointer<Int16>) -> Double {
        guard !samples.isEmpty else {
            return 0
        }
        var sum: Double = 0
        for sample in samples {
            let normalized = Double(sample) / Double(Int16.max)
            sum += normalized * normalized
        }
        let rms = (sum / Double(samples.count)).squareRoot()
        return min(rms / loudSpeechRMS, 1)
    }

    /// 開人聲處理時接頭要的格式：取樣率跟著輸入，單聲道。
    static func monoFormat(matching inputFormat: AVAudioFormat) -> AVAudioFormat? {
        AVAudioFormat(standardFormatWithSampleRate: inputFormat.sampleRate, channels: 1)
    }

    /// 引擎要停著才能設（WWDC19 510）。設不起來（有人回報某些藍牙耳機會）就照不開錄，原因記進診斷紀錄。
    static func enableVoiceProcessing(on input: AVAudioInputNode) -> Bool {
        do {
            try input.setVoiceProcessingEnabled(true)
            return true
        } catch {
            DiagnosticLog.shared.record("人聲處理開不起來 \((error as NSError).code)")
            return false
        }
    }

    /// 交錯、不交錯都看 `stride`：不交錯時是 1，交錯時是聲道數。
    private static func copyFirstChannel(
        of buffer: AVAudioPCMBuffer,
        into mono: AVAudioPCMBuffer
    ) -> Bool {
        let frames = Int(buffer.frameLength)
        let frameStride = buffer.stride
        switch buffer.format.commonFormat {
        case .pcmFormatFloat32:
            return copySamples(
                buffer.floatChannelData,
                to: mono.floatChannelData,
                frames: frames,
                frameStride: frameStride
            )
        case .pcmFormatInt16:
            return copySamples(
                buffer.int16ChannelData,
                to: mono.int16ChannelData,
                frames: frames,
                frameStride: frameStride
            )
        case .pcmFormatInt32:
            return copySamples(
                buffer.int32ChannelData,
                to: mono.int32ChannelData,
                frames: frames,
                frameStride: frameStride
            )
        default:
            return false
        }
    }

    private static func copySamples<Sample>(
        _ source: UnsafePointer<UnsafeMutablePointer<Sample>>?,
        to destination: UnsafePointer<UnsafeMutablePointer<Sample>>?,
        frames: Int,
        frameStride: Int
    ) -> Bool {
        guard let source, let destination else {
            return false
        }
        for frame in 0 ..< frames {
            destination[0][frame] = source[0][frame * frameStride]
        }
        return true
    }
}
