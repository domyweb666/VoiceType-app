import Foundation

/// 待轉錄資料夾裡的錄音，照使用者的決定分三堆（`RecordingDecisions`）。
extension PendingRecordings {
    /// 按了「不要這段」的：跟文字稿的垃圾桶一樣放 30 天。
    struct Dropped: Identifiable, Equatable {
        let recording: Recording
        let droppedAt: Date

        var id: String {
            recording.id
        }
    }

    struct Shelves: Equatable {
        /// 留下的，排隊等整理（畫面上的「待轉錄」）。
        var kept: [Recording] = []
        /// 還沒決定的：不送出去，也不會自己刪掉。
        var undecided: [Recording] = []
        var dropped: [Dropped] = []
    }

    /// 每一堆都是最新的在最上面；丟掉的照丟的時間排。
    func shelves() throws -> Shelves {
        let decisions = RecordingDecisions()
        var shelves = Shelves()
        for recording in try list() {
            switch decisions.choice(forRecordingAt: recording.url) {
            case .kept:
                shelves.kept.append(recording)
            case .undecided:
                shelves.undecided.append(recording)
            case let .dropped(droppedAt):
                shelves.dropped.append(Dropped(recording: recording, droppedAt: droppedAt))
            }
        }
        shelves.dropped.sort { $0.droppedAt > $1.droppedAt }
        return shelves
    }

    /// 真的刪掉一段丟掉的錄音，連轉出來的字與進度檔。先刪有字的，再刪聲音：
    /// 中途失敗時錄音還在垃圾桶，看得到、可以再刪一次，不會剩下沒人管的字。
    func deleteDropped(recordingAt url: URL) throws {
        let leftovers = [
            RecordingTranscriptionJob.segmentsDirectory(for: url),
            RecordingTranscriptionJob.progressURL(for: url),
            RecordingMarks.fileURL(next: url),
            RecordingAppendTargets.fileURL(next: url),
            url,
        ]
        let fileManager = FileManager.default
        for file in leftovers where fileManager.fileExists(atPath: file.path) {
            do {
                try fileManager.removeItem(at: file)
            } catch {
                throw Failure.cannotDelete
            }
        }
        // 只剩「丟掉了」這個記號，沒有內容；刪不掉也不影響什麼。
        try? RecordingDecisions().clear(forRecordingAt: url)
    }

    /// 手機上已經轉出來的字；還沒轉、讀不到是空字串。
    static func transcribedText(ofRecordingAt url: URL) -> String {
        let progress = try? RecordingTranscriptionJob().loadProgress(for: url)
        return progress?.contiguousText ?? ""
    }
}
