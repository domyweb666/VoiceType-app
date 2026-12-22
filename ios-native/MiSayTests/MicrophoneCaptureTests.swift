import AVFoundation
@testable import MiSay
import XCTest

/// 組塊 S 片 S1：接回之後硬體格式可能變了，同一個檔要接著寫。不開麥克風，直接餵不同格式的聲音。
final class MicrophoneCaptureTests: XCTestCase {
    private var directory = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    func test錄音換硬體格式後同一個檔接著寫長度對得上() throws {
        let url = directory.appending(path: "switch.wav")
        let capture = try MicrophoneCapture(
            creatingAt: url,
            onSamples: { _, _ in },
            onEngineStopped: {}
        )
        // 48 kHz 單聲道一秒，再換 44.1 kHz 雙聲道一秒（像接上藍牙耳機），每段 0.1 秒。
        try feed(capture, sampleRate: 48000, channels: 1, tenthsOfSecond: 10)
        try feed(capture, sampleRate: 44100, channels: 2, tenthsOfSecond: 10)
        XCTAssertFalse(capture.hasWriteFailure)
        try capture.finish()

        let bytes = try Data(contentsOf: url)
        let dataBytes = bytes.littleEndianUInt32(at: 40)
        XCTAssertEqual(Int(dataBytes), bytes.count - WAVFileWriter.headerByteCount)
        // 轉換器有內部緩衝，頭尾會少一點點；兩秒左右就對。
        XCTAssertEqual(Double(dataBytes) / 32000, 2, accuracy: 0.15)
        XCTAssertEqual(dataBytes % 2, 0, "16-bit 一個樣本兩個 byte，不能錯位")
    }

    func test錄音回報音量與寫到的秒數() throws {
        let url = directory.appending(path: "level.wav")
        let reported = ReportedSamples()
        let capture = try MicrophoneCapture(
            creatingAt: url,
            onSamples: { level, elapsed in
                reported.level = level
                reported.elapsed = elapsed
            },
            onEngineStopped: {}
        )
        try feed(capture, sampleRate: 48000, channels: 1, tenthsOfSecond: 10)
        XCTAssertGreaterThan(reported.level, 0)
        XCTAssertLessThanOrEqual(reported.level, 1)
        XCTAssertEqual(reported.elapsed, Double(capture.writtenByteCount) / 32000, accuracy: 0.001)
        try capture.finish()
    }

    /// 開人聲處理時輸入可能是 5 聲道（Apple 論壇 thread 771530）。只有第一聲道有聲音：拿錯聲道或轉不過去，音量會是 0。
    func test五聲道的聲音只留第一聲道照樣寫成16kHz單聲道() throws {
        let url = directory.appending(path: "five.wav")
        let reported = ReportedSamples()
        let capture = try MicrophoneCapture(
            creatingAt: url,
            onSamples: { level, _ in reported.level = level },
            onEngineStopped: {}
        )
        let layout = try XCTUnwrap(
            AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | 5)
        )
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channelLayout: layout)
        let frames = AVAudioFrameCount(4410)
        for _ in 0 ..< 10 {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
            buffer.frameLength = frames
            let channelData = try XCTUnwrap(buffer.floatChannelData)
            for frame in 0 ..< Int(frames) {
                channelData[0][frame] = sin(Float(frame) * 0.05) * 0.5
                for channel in 1 ..< 5 {
                    channelData[channel][frame] = 0
                }
            }
            capture.handle(buffer)
        }
        XCTAssertGreaterThan(reported.level, 0)
        try capture.finish()

        let bytes = try Data(contentsOf: url)
        let dataBytes = bytes.littleEndianUInt32(at: 40)
        XCTAssertEqual(Double(dataBytes) / 32000, 1, accuracy: 0.1, "16 kHz 單聲道一秒是 32000 byte")
    }

    func test只留第一聲道_交錯的樣本也拿得對() throws {
        let layout = try XCTUnwrap(
            AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | 3)
        )
        let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16000,
            interleaved: true,
            channelLayout: layout
        )
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
        buffer.frameLength = 4
        let interleaved = try XCTUnwrap(buffer.int16ChannelData)[0]
        for frame in 0 ..< 4 {
            for channel in 0 ..< 3 {
                interleaved[frame * 3 + channel] = Int16(frame * 10 + channel)
            }
        }

        let mono = try XCTUnwrap(MicrophoneCapture.firstChannel(of: buffer))
        XCTAssertEqual(mono.format.channelCount, 1)
        XCTAssertEqual(mono.frameLength, 4)
        let monoSamples = try XCTUnwrap(mono.int16ChannelData)[0]
        XCTAssertEqual((0 ..< 4).map { monoSamples[$0] }, [0, 10, 20, 30])
    }

    private func feed(
        _ capture: MicrophoneCapture,
        sampleRate: Double,
        channels: AVAudioChannelCount,
        tenthsOfSecond: Int
    ) throws {
        let format = try XCTUnwrap(
            AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels)
        )
        let frames = AVAudioFrameCount(sampleRate / 10)
        for _ in 0 ..< tenthsOfSecond {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
            buffer.frameLength = frames
            let channelData = try XCTUnwrap(buffer.floatChannelData)
            for channel in 0 ..< Int(channels) {
                for frame in 0 ..< Int(frames) {
                    channelData[channel][frame] = sin(Float(frame) * 0.05) * 0.5
                }
            }
            capture.handle(buffer)
        }
    }

    private final class ReportedSamples {
        var level: Double = 0
        var elapsed: Double = 0
    }
}
