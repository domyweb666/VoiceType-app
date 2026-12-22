import Foundation
import os

/// 方塊 M2 的留存錄音（S2-5）：口語稿存進歷史後，錄音不刪，搬到這裡、用那篇的 id 命名。
/// 漏字時還有原音可以重轉（米最怕的事）。什麼時候可以刪照米 11/07 定的：文字稿存好才算可刪，再留 7 天；
/// 空間剩不到 1 GB 時，有文字稿的可以提早刪；潤飾一直沒成功的不刪；那篇文字稿刪了，錄音跟著刪。
/// 2026-12-21 起，不同意送 AI 的人，只有口語稿的也是 7 天後刪。判斷全部在 `RetainedRecordings+Rules.swift`。
struct RetainedRecordings {
    enum Failure: Error, Equatable {
        case cannotCreateDirectory
        case cannotMoveIn
    }

    static let keepAfterPolishSeconds: TimeInterval = 7 * 24 * 60 * 60
    static let lowSpaceBytes: Int64 = 1_000_000_000

    /// 只記數量（不含內容），規矩檔第 3 節。
    private static let logger = Logger(subsystem: "MiSay", category: "RetainedRecordings")
    private let fileManager = FileManager.default
    /// 測試用的暫存資料夾；nil 就是 App 自己的 Retained/。
    private let customDirectory: URL?

    init(directory: URL? = nil) {
        customDirectory = directory
    }

    func directoryURL() throws -> URL {
        let directory = try customDirectory ?? Self.defaultDirectoryURL()
        do {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: Recorder.fileProtection]
            )
        } catch {
            throw Failure.cannotCreateDirectory
        }
        return directory
    }

    private static func defaultDirectoryURL() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return base.appending(path: "Retained", directoryHint: .isDirectory)
    }

    func url(for transcriptID: UUID) throws -> URL {
        try directoryURL().appending(path: transcriptID.uuidString).appendingPathExtension("wav")
    }

    /// K4 起留存錄音可能是 m4a（一直留著的壓過）。
    func m4aURL(for transcriptID: UUID) throws -> URL {
        try directoryURL().appending(path: transcriptID.uuidString).appendingPathExtension("m4a")
    }

    /// 這篇現在留著的那個錄音檔（WAV 或 m4a），沒有就是 nil。
    func existingURL(for transcriptID: UUID) -> URL? {
        let candidates = [try? url(for: transcriptID), try? m4aURL(for: transcriptID)]
        return candidates.compactMap { $0 }.first { fileManager.fileExists(atPath: $0.path) }
    }

    func exists(for transcriptID: UUID) -> Bool {
        existingURL(for: transcriptID) != nil
    }

    /// 重新轉錄要 WAV：留著的是 m4a 就先解回 `<id>.wav`，解好才刪 m4a。之後一直留著的話會再壓回去。
    func wavForRetranscription(of transcriptID: UUID) throws -> URL? {
        let wav = try url(for: transcriptID)
        if fileManager.fileExists(atPath: wav.path) {
            return wav
        }
        let m4a = try m4aURL(for: transcriptID)
        guard fileManager.fileExists(atPath: m4a.path) else {
            return nil
        }
        try AudioCompressor.decodeToWAV(m4a, to: wav)
        try? fileManager.removeItem(at: m4a)
        return wav
    }

    /// K4 一直留著：這篇的 WAV 壓成 m4a（每小時約 14 MB）。先壓到 `.part`，壓完才換名、才刪 WAV：
    /// 壓到一半 App 被殺，原本的 WAV 還在。慢，叫的人要放背景跑，而且要先確定沒人在用這篇。
    func compressKept(_ transcriptID: UUID) {
        guard let wav = try? url(for: transcriptID), let m4a = try? m4aURL(for: transcriptID),
              fileManager.fileExists(atPath: wav.path)
        else {
            return
        }
        let partial = m4a.appendingPathExtension("part")
        do {
            try AudioCompressor.encode(wav, to: partial)
            if fileManager.fileExists(atPath: m4a.path) {
                try fileManager.removeItem(at: m4a)
            }
            try fileManager.moveItem(at: partial, to: m4a)
            try fileManager.removeItem(at: wav)
        } catch {
            // 壓不了就留 WAV：多佔空間，不少聲音。
            try? fileManager.removeItem(at: partial)
        }
    }

    /// 待轉錄的錄音搬進來（同一個 volume 是改名）。上一輪搬到一半留下同名檔時，先清掉舊的再搬。
    func retain(recordingAt source: URL, for transcriptID: UUID) throws {
        let destination = try url(for: transcriptID)
        do {
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            try fileManager.moveItem(at: source, to: destination)
        } catch {
            throw Failure.cannotMoveIn
        }
    }

    /// 照規則清掉可以刪的。刪不掉的留著下次再試：只佔空間，不影響任何一篇。
    /// 有讀不到的文字稿時，找不到對應那篇的錄音一律不刪：那可能是讀不到的那篇，錄音是它僅剩的一份。
    /// 垃圾桶裡的篇不算孤兒（2026-11-24）：放回來時錄音要還在。看不到垃圾桶有什麼時，孤兒一個都不刪。
    /// `excluding` 是正在用的那幾篇的 id（例如正在從錄音重新轉錄）：用到一半不刪。
    /// `declinedAt` 是不同意送 AI 的時間（`AppSettings.aiConsentDeclinedAt`）；沒給就不刪只有口語稿的。
    func purge(
        loaded: TranscriptStore.LoadResult,
        excluding busy: Set<String>,
        keepsForever: Bool = false,
        declinedAt: Date? = nil,
        now: Date = Date(),
        availableBytes: Int64? = RecordingSpace.availableBytes()
    ) {
        guard let directory = try? directoryURL(),
              let files = try? fileManager.contentsOfDirectory(
                  at: directory,
                  includingPropertiesForKeys: nil
              )
        else {
            return
        }
        let retainedIDs = files.compactMap {
            UUID(uuidString: $0.deletingPathExtension().lastPathComponent)
        }.filter { !busy.contains($0.uuidString) }
        // 先看檔名再讀內容：壞掉的那幾篇會被搬走，這一輪照樣保住它們的錄音。
        let store = TranscriptStore()
        let trashedIDs = try? store.trashedIDs()
        let trash = try? store.loadTrash()
        let readableIDs = (loaded.transcripts + (trash ?? [])).map(\.id)
        let seesWholeTrash = trash != nil
            && trashedIDs.map { $0.subtracting(readableIDs).isEmpty } == true
        let doomed = Self.idsToDelete(
            retainedIDs: retainedIDs,
            transcripts: loaded.transcripts,
            trashed: trash ?? [],
            trashedIDs: trashedIDs ?? [],
            busy: busy,
            deletesOrphans: loaded.unreadableCount == 0 && seesWholeTrash,
            keepsForever: keepsForever,
            declinedAt: declinedAt,
            now: now,
            availableBytes: availableBytes
        )
        var failed = 0
        for id in doomed where !removeFile(for: id) {
            failed += 1
        }
        if failed > 0 {
            Self.logger.error("留存錄音有 \(failed, privacy: .public) 個刪不掉，下次再試")
        }
    }

    /// 垃圾桶裡的篇真的刪掉之後叫：錄音跟著刪。正在用的跳過，刪不掉的也沒關係，下次 `purge` 當孤兒清。
    func remove(for transcriptIDs: [UUID], excluding busy: Set<String>) {
        for id in transcriptIDs where !busy.contains(id.uuidString) {
            removeFile(for: id)
        }
    }

    /// 沒有這個檔、刪不掉都回 false。
    @discardableResult
    private func removeFile(for transcriptID: UUID) -> Bool {
        guard let url = existingURL(for: transcriptID),
              (try? fileManager.removeItem(at: url)) != nil
        else {
            return false
        }
        // 重新轉錄做到一半留下的進度檔，跟錄音一起清；沒有就算了。
        try? fileManager.removeItem(at: RecordingTranscriptionJob.progressURL(for: url))
        return true
    }
}
