import Foundation

/// 錄完先問要不要留（2026-12-25 米選做法 A）：每段錄音旁邊放一個小檔 `<檔名>.decision.json`，記使用者按了什麼。
/// 留下的才准送出手機。沒有這個檔、壞掉、一時讀不到，一律當成還沒決定：寧可多問一次，也不自己送出去。
/// 丟掉、復原、放著都只改這個檔，錄音檔不搬，沒有搬到一半弄丟的事。
struct RecordingDecisions {
    enum Choice: Equatable {
        case undecided
        case kept
        case dropped(at: Date)
    }

    enum Failure: Error, Equatable {
        /// 錄音檔不在，記了也沒有意義。
        case recordingMissing
        /// 寫不進去：照原本的狀態，什麼都沒變。
        case cannotSave
        /// 現在的狀態不能這樣改，例如已經留下、正在整理的不能丟。
        case wrongState
    }

    private struct Stored: Codable {
        let choice: String
        let droppedAt: Date?
    }

    static let fileExtension = "decision.json"
    private static let undecidedValue = "undecided"
    private static let keptValue = "kept"
    private static let droppedValue = "dropped"
    private static let writeOptions: Data.WritingOptions = [
        .atomic,
        .completeFileProtectionUntilFirstUserAuthentication,
    ]

    func choice(forRecordingAt recordingURL: URL) -> Choice {
        guard let data = try? Data(contentsOf: Self.fileURL(next: recordingURL)),
              let stored = try? JSONDecoder().decode(Stored.self, from: data)
        else {
            return .undecided
        }
        if stored.choice == Self.keptValue {
            return .kept
        }
        // 沒記到哪天丟的，算不出何時到期：當成還沒決定，回到看得到的地方。
        if stored.choice == Self.droppedValue, let droppedAt = stored.droppedAt {
            return .dropped(at: droppedAt)
        }
        return .undecided
    }

    func save(_ choice: Choice, forRecordingAt recordingURL: URL) throws {
        guard FileManager.default.fileExists(atPath: recordingURL.path) else {
            throw Failure.recordingMissing
        }
        let stored = switch choice {
        case .undecided:
            Stored(choice: Self.undecidedValue, droppedAt: nil)
        case .kept:
            Stored(choice: Self.keptValue, droppedAt: nil)
        case let .dropped(droppedAt):
            Stored(choice: Self.droppedValue, droppedAt: droppedAt)
        }
        do {
            let data = try JSONEncoder().encode(stored)
            try data.write(to: Self.fileURL(next: recordingURL), options: Self.writeOptions)
        } catch {
            throw Failure.cannotSave
        }
    }

    /// 錄音整理完或刪掉之後叫。沒有這個檔不算錯。
    func clear(forRecordingAt recordingURL: URL) throws {
        let url = Self.fileURL(next: recordingURL)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        try FileManager.default.removeItem(at: url)
    }

    static func fileURL(next recordingURL: URL) -> URL {
        recordingURL.deletingPathExtension().appendingPathExtension(fileExtension)
    }
}
