import Foundation

/// 接著錄的那段要接回哪一篇、哪個位置，存在錄音旁邊（`<檔名>.append.json`）。
/// 2026-12-25 以前只記在記憶體；現在可以「先放著」，隔幾天、App 重開之後才留下，也要接回同一個地方。
/// 裡面有游標前後各一小段字（`InsertionPoint`），所以跟文字稿一樣開檔案保護，錄音刪掉時一起刪。
struct RecordingAppendTargets {
    enum Failure: Error, Equatable {
        /// 檔在但一時讀不到：先不整理，不然會變成獨立的一篇。
        case cannotRead
    }

    static let fileExtension = "append.json"
    private static let writeOptions: Data.WritingOptions = [
        .atomic,
        .completeFileProtectionUntilFirstUserAuthentication,
    ]

    /// 一開錄就記：`name` 是錄音檔名，停止後它用同一個名字搬進待轉錄。
    func save(_ target: TranscriptionQueue.AppendTarget, forRecordingNamed name: String) throws {
        let recordingURL = try PendingRecordings().directoryURL().appending(path: name)
        let data = try JSONEncoder().encode(target)
        try data.write(to: Self.fileURL(next: recordingURL), options: Self.writeOptions)
    }

    /// 不是接著錄的回 nil；檔壞了也回 nil，那段會留成獨立的一篇，字不會丟。
    func load(forRecordingAt recordingURL: URL) throws -> TranscriptionQueue.AppendTarget? {
        let url = Self.fileURL(next: recordingURL)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw Failure.cannotRead
        }
        return try? JSONDecoder().decode(TranscriptionQueue.AppendTarget.self, from: data)
    }

    func delete(forRecordingAt recordingURL: URL) {
        // 不是接著錄的沒有這個檔，刪不到不算錯。
        try? FileManager.default.removeItem(at: Self.fileURL(next: recordingURL))
    }

    static func fileURL(next recordingURL: URL) -> URL {
        recordingURL.deletingPathExtension().appendingPathExtension(fileExtension)
    }
}
