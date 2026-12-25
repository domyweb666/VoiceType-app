@testable import MiSay
import XCTest

/// 2026-12-09 米：「兩個並存，先比」。Apple 本機轉錄的接線：設定值、選了它就絕不改送 OpenAI、失敗講人話。
/// 模擬器跑不了 Apple 的語音模型，所以這裡驗的是「不能用」那一邊；真的轉出字只有米的手機驗得到。
/// 只准在模擬器跑（會存金鑰、寫進待轉錄旁的進度檔）。
@MainActor
final class AppleTranscriberTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let fakeKey = "sk-test-假金鑰-本機轉錄用"
    private let suiteName = "AppleTranscriberTests"
    private var directory = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUp() async throws {
        try keyStore.save(fakeKey)
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        try FileManager.default.removeItem(at: directory)
    }

    func test轉錄設定預設是iPhone內建選了存得住認不得的值退回iPhone內建() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.set("openAI", forKey: "transcriptionEngine")
        XCTAssertEqual(
            AppSettings(defaults: defaults).transcriptionEngine,
            .appleOnDevice,
            "舊版存的 OpenAI 不算數，一律改用 iPhone 內建"
        )

        AppSettings(defaults: defaults).transcriptionEngine = .openAI
        XCTAssertEqual(AppSettings(defaults: defaults).transcriptionEngine, .openAI)

        defaults.set("沒這種引擎", forKey: "transcriptionEngineV2")
        XCTAssertEqual(AppSettings(defaults: defaults).transcriptionEngine, .appleOnDevice)
    }

    func test本機轉錄失敗原因講人話() {
        XCTAssertEqual(
            RecordingResultView.reason(for: .unavailable),
            "這支手機現在不能用 iPhone 內建轉錄。"
        )
        XCTAssertEqual(
            RecordingResultView.reason(for: .modelNotInstalled),
            "Apple 的語音模型還沒下載好，連上網路後再試一次。"
        )
        XCTAssertEqual(
            RecordingResultView.reason(for: .analysisFailed),
            "Apple 本機沒有轉出這段錄音，再試一次。"
        )
    }

    func test本機轉錄比較頁摘要講兩邊字數與花了幾秒() {
        XCTAssertEqual(
            AppleComparisonView.summary(appleText: "一二三四五", seconds: 42, rawText: "一二三"),
            "Apple 本機 5 字，花了 42 秒。口語稿 3 字。"
        )
    }

    func test本機轉錄不能用時一段都不改送OpenAI() async throws {
        try await skipIfAppleWorksHere()
        let job = RecordingTranscriptionJob(transcriber: makeTranscriber(), engine: .appleOnDevice)
        do {
            _ = try await job.transcribe(recordingAt: makeRecording(seconds: 60))
            XCTFail("應該要拋錯")
        } catch let failure as AppleTranscriber.Failure {
            XCTAssertEqual(failure, .unavailable)
        }
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0, "選了 Apple 本機，聲音不准送出去")
    }

    func test本機轉錄不能用時流水停下錄音檔留著沒送出去() async throws {
        try await skipIfAppleWorksHere()
        let recording = try makeRecording(seconds: 60)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.transcriptionEngine = .appleOnDevice
        let queue = TranscriptionQueue(transcriber: makeTranscriber(), settings: settings)

        let outcome = await queue.process(recordingAt: recording)
        XCTAssertEqual(outcome, .onDeviceTranscriptionFailed(.unavailable))
        XCTAssertTrue(FileManager.default.fileExists(atPath: recording.path))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    func test本機轉錄邊錄邊轉沒轉出來的段錄音中不再重跑() async throws {
        try await skipIfAppleWorksHere()
        let live = try makeRecording(seconds: 12 * 60)
        let finalURL = directory.appending(path: "final.wav")
        let job = RecordingTranscriptionJob(transcriber: makeTranscriber(), engine: .appleOnDevice)

        await job.transcribeFinishedSegments(ofLive: live, progressAt: finalURL)
        let progress = try job.loadProgress(for: finalURL)
        XCTAssertEqual(progress.liveSkippedSegments, [0], "第一段沒轉出來就記下、這一輪收工")
        XCTAssertTrue(progress.segmentTexts.isEmpty)
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0)
    }

    /// 哪天模擬器也跑得了 Apple 的語音模型，「不能用」這幾條就不成立，跳過，不要假紅。
    private func skipIfAppleWorksHere() async throws {
        let isSupported = await AppleTranscriber.isSupported()
        try XCTSkipIf(isSupported, "這台跑得了 Apple 本機轉錄，不能用的情況測不到")
    }

    private func makeTranscriber() -> Transcriber {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = OpenAIClient(session: URLSession(configuration: configuration))
        return Transcriber(client: client, retryBaseDelaySeconds: 0.01)
    }

    /// 全是靜音。
    private func makeRecording(seconds: Int) throws -> URL {
        let url = directory.appending(path: "rec-\(UUID().uuidString).wav")
        var writer = try WAVFileWriter(creatingAt: url)
        let oneSecond = Data(repeating: 0, count: 32000)
        for _ in 0 ..< seconds {
            try writer.append(pcm: oneSecond)
        }
        try writer.finish()
        // 這裡測的是留下之後的事。
        try RecordingDecisions().save(.kept, forRecordingAt: url)
        return url
    }
}
