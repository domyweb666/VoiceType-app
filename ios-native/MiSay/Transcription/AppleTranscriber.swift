import AVFoundation
import Foundation
import Speech

/// 方塊 M3 的第二條路（2026-12-09 米：「兩個並存，先比」）：一段 WAV → 口語稿，用 iPhone 自己的語音模型
/// （iOS 26 的 SpeechAnalyzer）。聲音不離開手機、不用金鑰、不花錢；模型第一次要連網下載。
/// 這條路不帶提示詞與自訂詞彙（2026-12 查 Apple 文件與論壇：SpeechTranscriber 不收）。
/// 切段、續轉、漏字判斷照舊在 `RecordingTranscriptionJob`。模擬器跑不了這個模型，轉不轉得出字只有真機知道。
enum AppleTranscriber {
    enum Failure: Error, Equatable {
        /// 這版 iOS、這支手機跑不了，或沒有臺灣華語的模型。
        case unavailable
        /// 語音模型還沒裝好，這次也下載不了（多半是沒網路）。
        case modelNotInstalled
        /// 模型在，但這段沒轉出來。
        case analysisFailed
    }

    static let localeIdentifier = "zh-TW"
    /// 系統回「相近的語言」時只收臺灣的：對到別的地區可能轉出簡體，寧可當成不能用。
    static let regionCode = "TW"

    static func isSupported() async -> Bool {
        guard #available(iOS 26.0, *) else {
            return false
        }
        return await supportedLocale() != nil
    }

    /// 設定裡選 Apple 本機時叫：模型沒裝就下載，裝好才回來。
    static func prepareModel() async throws {
        guard #available(iOS 26.0, *), let locale = await supportedLocale() else {
            throw Failure.unavailable
        }
        try await install(SpeechTranscriber(locale: locale, preset: .transcription))
    }

    /// 一段（約 5 分鐘）WAV → 口語稿。每段開一個新的分析器，做完就收掉。
    static func transcribe(wav: Data) async throws -> String {
        guard #available(iOS 26.0, *), let locale = await supportedLocale() else {
            throw Failure.unavailable
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        try await install(transcriber)
        // 分析器只收檔案或聲音串流；這段是從原檔切出來的資料，先落成暫存檔，做完就刪。
        let fileURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appendingPathExtension("wav")
        defer { try? FileManager.default.removeItem(at: fileURL) }
        let audioFile: AVAudioFile
        do {
            try wav.write(to: fileURL, options: writeOptions)
            audioFile = try AVAudioFile(forReading: fileURL)
        } catch {
            DiagnosticLog.shared.record("Apple 本機轉錄：這段落不了暫存檔，\(kind(of: error))")
            throw Failure.analysisFailed
        }
        return try await analyze(audioFile, with: transcriber)
    }

    /// 整個錄音檔照平常的刀位切段、逐段轉，接成一篇。給「跟 Apple 本機比」用：不記進度，中斷就從頭。
    static func transcribe(
        recordingAt recordingURL: URL,
        onSegment: @MainActor (Int, Int) -> Void
    ) async throws -> String {
        let segments = try WAVSegmenter.plan(recordingURL)
        var text = ""
        for (index, segment) in segments.enumerated() {
            try Task.checkCancellation()
            await onSegment(index + 1, segments.count)
            text += try await transcribe(wav: WAVSegmenter.read(segment, from: recordingURL))
        }
        return text
    }

    /// 錄音中手機可能鎖著：暫存檔要鎖著也寫得進去。
    private static let writeOptions: Data.WritingOptions = [
        .atomic,
        .completeFileProtectionUntilFirstUserAuthentication,
    ]

    @available(iOS 26.0, *)
    private static func supportedLocale() async -> Locale? {
        guard SpeechTranscriber.isAvailable else {
            return nil
        }
        let wanted = Locale(identifier: localeIdentifier)
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else {
            return nil
        }
        guard locale.region?.identifier == regionCode else {
            DiagnosticLog.shared.record("Apple 語音模型對到 \(locale.identifier)，不是臺灣的，不用")
            return nil
        }
        return locale
    }

    @available(iOS 26.0, *)
    private static func install(_ transcriber: SpeechTranscriber) async throws {
        do {
            let request = try await AssetInventory.assetInstallationRequest(
                supporting: [transcriber]
            )
            guard let request else {
                return
            }
            DiagnosticLog.shared.record("Apple 語音模型開始下載")
            // 按停止時邊錄邊轉那一輪會被取消、而且有人在等它收工：下載要跟著停，不能讓停止鍵卡住。
            try await withTaskCancellationHandler {
                try await request.downloadAndInstall()
            } onCancel: {
                request.progress.cancel()
            }
            DiagnosticLog.shared.record("Apple 語音模型裝好了")
        } catch {
            if Task.isCancelled || error is CancellationError {
                throw CancellationError()
            }
            DiagnosticLog.shared.record("Apple 語音模型裝不了：\(kind(of: error))")
            throw Failure.modelNotInstalled
        }
    }

    /// 字從結果串流一塊一塊收；分析器收尾後串流才會結束。
    /// 被取消（按停止、離開比較頁）時叫分析器馬上停，不讓人等這一段跑完。
    @available(iOS 26.0, *)
    private static func analyze(
        _ audioFile: AVAudioFile,
        with transcriber: SpeechTranscriber
    ) async throws -> String {
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collecting = Task {
            try await transcriber.results.reduce(into: "") { text, result in
                text += String(result.text.characters)
            }
        }
        do {
            let text = try await withTaskCancellationHandler {
                if let lastSample = try await analyzer.analyzeSequence(from: audioFile) {
                    try await analyzer.finalizeAndFinish(through: lastSample)
                } else {
                    await analyzer.cancelAndFinishNow()
                }
                return try await collecting.value
            } onCancel: {
                Task { await analyzer.cancelAndFinishNow() }
            }
            try Task.checkCancellation()
            return text
        } catch {
            // 不管哪一步丟錯，都把分析器與收字的那條線收掉，不留著佔語音模型。
            collecting.cancel()
            await analyzer.cancelAndFinishNow()
            if Task.isCancelled || error is CancellationError {
                throw CancellationError()
            }
            DiagnosticLog.shared.record("Apple 本機轉錄沒轉出來：\(kind(of: error))")
            throw Failure.analysisFailed
        }
    }

    /// 診斷紀錄只記錯誤的種類與代碼，不記內容。
    private static func kind(of error: Error) -> String {
        let nsError = error as NSError
        return "\(nsError.domain) \(nsError.code)"
    }
}
