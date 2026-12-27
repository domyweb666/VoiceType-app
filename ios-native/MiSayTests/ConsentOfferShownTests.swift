@testable import MiSay
import SwiftUI
import XCTest

/// 2026-12-20 自己跳出來問同意：那張頁真的升起來才算問過。畫面真的放進視窗，等它自己升起來。
/// 待轉錄頁要右滑才走得到，這裡測不到。
/// 只准在模擬器跑：會存假金鑰、寫進歷史與待轉錄資料夾、改 App 的同意設定，測完清掉。
@MainActor
final class ConsentOfferShownTests: XCTestCase {
    private let keyStore = TestKeyStore()
    private let store = TranscriptStore()
    private let suiteName = "ConsentOfferShownTests"
    private var savedIDs: [UUID] = []
    private var window: UIWindow?

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-升起用")
        AppSettings.shared.resetAIConsent()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        savedIDs = []
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
        try keyStore.delete()
        FakeOpenAIServer.reset()
        UserDefaults().removePersistentDomain(forName: suiteName)
        for id in savedIDs {
            try? FileManager.default.removeItem(at: RetainedRecordings().url(for: id))
            try? store.delete(id: id)
        }
    }

    func test詳情頁_升起來才記成問過() async throws {
        let transcript = Transcript(durationSeconds: 60, rawText: "口語。")
        try store.save(transcript)
        savedIDs.append(transcript.id)
        let queue = try makeQueue()
        show(
            NavigationStack {
                TranscriptDetailView(transcript: transcript, onDelete: { _ in })
            }
            .environment(queue)
            .environment(Recorder())
        )
        try await waitUntil { queue.offeredConsent.contains(transcript.id) }
        XCTAssertTrue(queue.offeredConsent.contains(transcript.id))
        XCTAssertFalse(queue.canOfferConsent(for: transcript.id))
        XCTAssertEqual(FakeOpenAIServer.requestCount, 0, "還沒按同意，什麼都不送")
    }

    func test錄音面板_升起來才記成問過() async throws {
        FakeOpenAIServer.reply = .http(status: 200, body: #"{"text":"口語。"}"#)
        let queue = try makeQueue()
        let recording = try makeRecording()
        show(panel(queue: queue, recordingURL: recording))
        try await waitUntil { !queue.offeredConsent.isEmpty }
        let asked = try XCTUnwrap(queue.offeredConsent.first)
        savedIDs.append(asked)
        XCTAssertEqual(try store.load(id: asked)?.rawText, "口語。")
        XCTAssertEqual(FakeOpenAIServer.requestCount, 1, "只有轉錄")
    }

    func test錄音面板_沒升起來不記_之後打開那篇還會問() throws {
        let queue = try makeQueue()
        let kept = Transcript(durationSeconds: 60, rawText: "口語。")
        // 沒放進視窗，那張頁升不起來。
        panel(queue: queue, recordingURL: URL(fileURLWithPath: "/rec.wav")).keepRaw(kept)
        XCTAssertTrue(queue.offeredConsent.isEmpty)
        XCTAssertTrue(queue.canOfferConsent(for: kept.id))
    }
}

// MARK: - 工具

private extension ConsentOfferShownTests {
    func panel(queue: TranscriptionQueue, recordingURL: URL) -> RecordingResultView {
        RecordingResultView(
            queue: queue,
            recordingURL: recordingURL,
            captureGaps: .init(),
            onOpenTranscript: { _ in }
        )
    }

    func show(_ view: some View) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let shown = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        shown.rootViewController = UIHostingController(rootView: view)
        shown.makeKeyAndVisible()
        window = shown
    }

    /// 最多等十秒；等不到就往下走，讓後面的斷言講哪裡不對。
    func waitUntil(_ isDone: () -> Bool) async throws {
        for _ in 0 ..< 100 where !isDone() {
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    func makeQueue() throws -> TranscriptionQueue {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let session = URLSession(configuration: configuration)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        settings.transcriptionEngine = .openAI
        return TranscriptionQueue(
            transcriber: Transcriber(
                client: OpenAIClient(session: session),
                retryBaseDelaySeconds: 0.01
            ),
            polisher: Polisher(
                client: ClaudeClient(session: session),
                retryBaseDelaySeconds: 0.01,
                route: { .ownKey }
            ),
            settings: settings
        )
    }

    /// 一分鐘的靜音。整理完會搬進留存區，收尾時照那一篇的 id 刪。
    func makeRecording() throws -> URL {
        let url = try PendingRecordings().directoryURL()
            .appending(path: "rec-\(UUID().uuidString).wav")
        var writer = try WAVFileWriter(creatingAt: url)
        try writer.append(pcm: Data(repeating: 0, count: 60 * 32000))
        try writer.finish()
        // 這裡測的是留下之後的事。
        try RecordingDecisions().save(.kept, forRecordingAt: url)
        return url
    }
}
