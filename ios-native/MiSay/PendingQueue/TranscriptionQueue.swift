import Foundation
import Observation
import UIKit

/// 方塊 M2 的流水（片 D5）：停止 → 收檔 → 使用者按「留下」（`+Decision`）→ 判斷有金鑰 → 轉錄 → 口語稿存進歷史後才刪錄音檔 → 潤飾 → 草稿存進同一篇。
/// 條件齊了從最舊的開始自動續轉；某一筆失敗就停、不重跑（安全標準四）。同一段不會同時送兩次（inFlight）。
/// 畫面只讀 `activity`；要觸發用 `process` 或 `processPending`。
/// 拆檔（S2-0）：本檔是一筆的轉錄與存口語稿，`+Polishing` 潤飾、`+Pending` 自動續轉、`+Append` 接著錄接回去。
@Observable
@MainActor
final class TranscriptionQueue {
    /// 一筆錄音整理到哪：給錄音面板（D6）畫「整理中…第 2／3 段」。
    enum Activity: Equatable {
        case idle
        case transcribing(recording: String, segment: Int, totalSegments: Int)
        case polishing(recording: String)
    }

    /// 一筆錄音整理完的結局。口語稿一存進歷史，錄音檔就刪了（PRD）；潤飾失敗時口語稿還在歷史裡。
    enum Outcome: Equatable {
        /// 使用者還沒按「留下」（或丟掉了）：什麼都沒送，錄音沒動。
        case notKept
        case noAPIKey
        case transcriptionFailed(OpenAIClient.Failure)
        /// 設定選了 Apple 本機，手機上沒轉出來：錄音還在待轉錄，沒送出去、沒扣款。
        case onDeviceTranscriptionFailed(AppleTranscriber.Failure)
        case polishFailed(Transcript, OpenAIClient.Failure)
        case finished(Transcript)
        /// 使用者沒同意把文字送給 Claude：口語稿存好了、沒有送，不算失敗。
        case awaitingConsent(Transcript)
        /// 口語稿存不進歷史：錄音檔還在待轉錄（沒動）。
        case storageFailed
        /// 潤飾回來了但存不進去：口語稿那一版還在歷史裡，錄音檔已刪。
        case draftNotSaved(Transcript)
        /// 錄音檔讀不到或切不了段（不是 OpenAI 的事）：檔還在待轉錄，沒送出去的不扣款。
        case recordingUnreadable
        /// 進度檔在但一時讀不到：錄音、轉好的段都還在，這一筆先跳過，下一輪再試。
        case progressUnreadable
        /// 從錄音重新轉錄：這篇已經接過補錄，留存的錄音只有第一段，不重轉。沒送出去、稿子沒動。
        case alreadyCombined
        /// 口語稿存好了但錄音檔搬不進留存區（S2-5 起不刪、改搬）：下一輪會從進度檔接回同一篇再存一次、
        /// 再潤飾一次（潤飾會再扣款）。名字沿用舊的，畫面已經接這個結局。
        case recordingNotDeleted(Transcript)
    }

    /// `Result` 的失敗那一邊要是 Error；包一層讓轉錄、存口語稿這兩步能把要停下來的結局帶回來。
    /// `value` 是 nil 表示被取消：不給結局，呼叫端當沒發生。
    struct StoppedOutcome: Error {
        let value: Outcome?
    }

    /// K3 接著錄要接到哪一篇；`insertion` 是打字時記下的游標位置，nil 就接在最後面。
    struct AppendTarget: Codable, Equatable {
        let transcriptID: UUID
        let insertion: InsertionPoint?
    }

    /// 畫面只讀；會改它的只有這個型別自己的幾個檔（本檔與 `TranscriptionQueue+` 開頭的）。
    /// S2-7：整理中螢幕不自動暗，按鎖屏時跟系統要最後約 30 秒把手上這段做完。
    var activity = Activity.idle {
        didSet { keepWorkingIfBusy() }
    }

    /// OpenAI 拒收（4xx）或讀不出來的錄音檔名：再送一次也一樣，自動續轉跳過它們，待轉錄清單標出來給使用者刪。
    /// 只記在記憶體：重開米說會再試一次（2026-11-02 米：照建議，不讓一筆擋住後面的）。
    var refusedRecordings: Set<String> = []
    /// 在飛的錄音檔名與正在潤飾的篇 id（S2-4：補潤飾時不重送同一篇）。
    var inFlight: Set<String> = []
    /// 正在從錄音重新轉錄的篇：編輯頁先鎖著，打的字等一下會被整篇換掉。
    var retranscribing: Set<UUID> = []
    var isProcessingPending = false
    /// 最近一次自動續轉（S2-7）：回到前景時要取消重來的就是它。
    var pendingRun: Task<Void, Never>?
    /// 邊錄邊轉那一輪（S4-1）；沒在錄是 nil。
    var liveRun: Task<Void, Never>?
    /// K3 接著錄：錄音檔名 → 要接到哪一篇；口語稿存好後換成「新那篇的 id → 要接到哪一篇」。
    /// 檔名那份也存在錄音旁邊（`RecordingAppendTargets`），先放著、重開 App 之後才留下也接得回去；
    /// 換成 id 之後只記在記憶體：整理到一半 App 被殺，那段會變成獨立的一篇，字不會丟。
    var appendTargets: [String: AppendTarget] = [:]
    var appendTargetsByTranscript: [UUID: AppendTarget] = [:]
    /// 已經接回原篇的那幾段（那段的 id → 原篇）：手上還拿著舊的那段時，不准再整理一次又存出來。
    var mergedAppends: [UUID: UUID] = [:]
    /// 自己跳出來問過同意的篇：那張頁真的升起來才記（`canOfferConsent`）。
    @ObservationIgnored var offeredConsent: Set<UUID> = []
    /// 打字時在游標處接著錄，等的時候那附近被改掉、只好接在最後面的篇；詳情頁打開時講一聲就拿掉。
    var insertionsMovedToEnd: Set<UUID> = []
    /// 正開在詳情頁的篇：往它接字要交給那頁自己接（存檔順序寫在 `TranscriptionQueue+Append.swift`）。
    @ObservationIgnored var openEditors: [UUID: OpenEditor] = [:]
    /// 整理好了，等編輯頁收鍵盤才接回去的那幾段。只記在記憶體：App 被殺就留成獨立的一篇。
    @ObservationIgnored var waitingAppends: [WaitingAppend] = []
    /// 還沒決定的那幾段先在手機上轉到哪、正在轉的、按了留下正在等它的（`+Decision`）。
    var previews: [String: PreviewState] = [:] {
        didSet { keepWorkingIfBusy() }
    }

    @ObservationIgnored var previewTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var waitingForPreview: Set<String> = []
    var lastBackgroundedAt: Date?
    private let workingHold = BackgroundTimeHold()

    let pending = PendingRecordings()
    let retained = RetainedRecordings()
    /// 只有 OpenAI 轉錄要金鑰；iPhone 內建不用。
    private let openAIKeyStore = APIKeyStore(.openAI)
    let store = TranscriptStore()
    let transcriber: Transcriber
    let polisher: Polisher
    let settings: AppSettings

    /// 模型、提示詞、詞彙每一筆開始時才從 M7 讀（片 F2～F4）：改了設定，下一筆就照新的走。
    init(
        transcriber: Transcriber = Transcriber(),
        polisher: Polisher = Polisher(),
        settings: AppSettings = .shared
    ) {
        self.transcriber = transcriber
        self.polisher = polisher
        self.settings = settings
    }

    /// 整理一筆。待轉錄的錄音要送出手機只有這一個入口：沒有「留下」的記號就不往下走。
    /// 已經在飛的那一筆直接回 nil（不重送）。
    func process(recordingAt url: URL) async -> Outcome? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return .recordingUnreadable
        }
        guard isKept(url) else {
            return .notKept
        }
        await finishPreviewBeforeProcessing(url.lastPathComponent)
        return await processKept(recordingAt: url)
    }

    private func processKept(recordingAt url: URL) async -> Outcome? {
        let name = url.lastPathComponent
        guard !inFlight.contains(name) else {
            return nil
        }
        inFlight.insert(name)
        defer {
            inFlight.remove(name)
            resetActivity(ifShowing: name)
        }

        if settings.transcriptionEngine == .openAI, (try? openAIKeyStore.read()) == nil {
            return .noAPIKey
        }

        let job = RecordingTranscriptionJob(
            transcriber: transcriber,
            vocabulary: settings.vocabulary,
            engine: settings.transcriptionEngine
        )
        let rawText: String
        switch await transcribe(url, with: job) {
        case let .success(text):
            rawText = text
        case let .failure(stopped):
            return stopped.value
        }

        let transcript: Transcript
        switch saveRawThenRetainRecording(rawText, recordingAt: url, job: job) {
        case let .success(saved):
            transcript = saved
        case let .failure(outcome):
            return outcome.value
        }
        activity = .polishing(recording: name)
        let polishKey = transcript.id.uuidString
        inFlight.insert(polishKey)
        defer { finishInFlight(polishKey) }
        return await polishOrNotifyRaw(transcript)
    }

    /// 轉錄這一步。OpenAI 的錯原樣帶回；讀不到錄音是 `.recordingUnreadable`；被取消時不給結局。
    /// 進度檔一時讀不到是 `.progressUnreadable`，跳過這一筆。
    /// S2-6：其他錯（金鑰一時讀不到、進度檔寫不進去）不是錄音壞了，當成「等一下再試」，不標紅字叫人刪。
    func transcribe(
        _ url: URL,
        with job: RecordingTranscriptionJob
    ) async -> Result<String, StoppedOutcome> {
        do {
            let text = try await job.transcribe(recordingAt: url) { [weak self] segment, total in
                self?.activity = .transcribing(
                    recording: url.lastPathComponent,
                    segment: segment,
                    totalSegments: total
                )
            }
            // 設定頁那把金鑰（2026-12-10 起是 Claude 的）看潤飾的結果，轉錄不記。
            return .success(text)
        } catch let error as OpenAIClient.Failure {
            return .failure(StoppedOutcome(value: .transcriptionFailed(error)))
        } catch let failure as AppleTranscriber.Failure {
            return .failure(StoppedOutcome(value: .onDeviceTranscriptionFailed(failure)))
        } catch is CancellationError {
            return .failure(StoppedOutcome(value: nil))
        } catch is WAVSegmenter.Failure, Transcriber.Failure.cannotReadFile {
            return .failure(StoppedOutcome(value: .recordingUnreadable))
        } catch RecordingTranscriptionJob.Failure.cannotReadProgress {
            DiagnosticLog.shared.record("轉錄進度一時讀不到，等一下再試")
            return .failure(StoppedOutcome(value: .progressUnreadable))
        } catch {
            DiagnosticLog.shared.record("轉錄停下，等一下再試：\(type(of: error))")
            return .failure(StoppedOutcome(value: .transcriptionFailed(.malformedResponse)))
        }
    }

    /// 口語稿落地之後才准把錄音搬離待轉錄（安全標準二）；搬好之後才清進度檔，
    /// 不然錄音搬不走時進度也沒了，下一輪只能整段重送。S2-5 起錄音不刪，搬進留存區等文字稿存好再留 7 天。
    private func saveRawThenRetainRecording(
        _ rawText: String,
        recordingAt url: URL,
        job: RecordingTranscriptionJob
    ) -> Result<Transcript, StoppedOutcome> {
        let name = url.lastPathComponent
        let transcript: Transcript
        let target: AppendTarget?
        do {
            target = try appendTarget(forRecordingAt: url)
            transcript = try makeTranscript(rawText, recordingAt: url, job: job)
            try store.save(transcript)
        } catch RecordingTranscriptionJob.Failure.cannotReadProgress {
            return .failure(StoppedOutcome(value: .progressUnreadable))
        } catch RecordingAppendTargets.Failure.cannotRead {
            return .failure(StoppedOutcome(value: .progressUnreadable))
        } catch {
            return .failure(StoppedOutcome(value: .storageFailed))
        }
        appendTargets[name] = nil
        RecordingAppendTargets().delete(forRecordingAt: url)
        if let target {
            appendTargetsByTranscript[transcript.id] = target
        }
        do {
            try retained.retain(recordingAt: url, for: transcript.id)
        } catch {
            return .failure(StoppedOutcome(value: .recordingNotDeleted(transcript)))
        }
        job.cleanUp(recordingAt: url)
        RecordingMarks().delete(forRecordingAt: url)
        // 錄音已經搬走，記號留著也沒有東西可以送；刪不掉不算錯。
        try? RecordingDecisions().clear(forRecordingAt: url)
        return .success(transcript)
    }

    /// 進度檔一時讀不到就丟錯：id 對不上會多一篇，錄音與進度都還在，下一輪再來。
    private func makeTranscript(
        _ rawText: String,
        recordingAt url: URL,
        job: RecordingTranscriptionJob
    ) throws -> Transcript {
        let name = url.lastPathComponent
        let duration = (try? pending.list().first { $0.id == name }?.durationSeconds) ?? 0
        var transcript = try Transcript(
            id: job.transcriptID(forRecordingAt: url),
            durationSeconds: duration,
            rawText: rawText,
            possiblyMissingSegments: job.possiblyMissingSegments(forRecordingAt: url),
            polishedChunks: job.polishedChunks(
                matching: rawText,
                polishedWith: polishSettingsKey,
                forRecordingAt: url
            )
        )
        let marks = RecordingMarks().load(forRecordingAt: url)
        transcript.marks = marks.isEmpty ? nil : marks
        transcript.timeline = try job.timeline(forRecordingAt: url)
        return transcript
    }

    private func keepWorkingIfBusy() {
        let isBusy = activity != .idle || isPreviewing
        UIApplication.shared.isIdleTimerDisabled = isBusy
        if isBusy {
            workingHold.begin()
        } else {
            workingHold.end()
        }
    }

    /// 只有正在顯示的是這一筆時才歸零：面板與續轉可能同時各跑一筆，不能蓋掉另一筆的進度。
    func resetActivity(ifShowing recording: String) {
        switch activity {
        case let .transcribing(name, _, _), let .polishing(name):
            if name == recording {
                activity = .idle
            }
        case .idle:
            break
        }
    }
}
