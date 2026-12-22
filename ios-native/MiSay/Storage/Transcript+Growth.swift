import Foundation

/// 這篇長大過程裡的一點：那時候文字稿有幾個字。
struct GrowthPoint: Codable, Hashable {
    let date: Date
    let characters: Int
    /// 人打的字。整理出來的、補錄接進來的是 false。
    let isEdit: Bool
}

/// 成長紀錄（2026-12-20 米：「開工」，依 12/20 交接）：看得到這篇從幾個字寫到幾個字、整理過幾次。
/// 只算這一篇，不算連續天數，也不催人寫完。
/// 每次存檔都會走到這裡，所以一次只數一遍字數；舊稿第一次要記時才把以前的版本補數一次。
extension Transcript {
    /// 一點只有三個小欄位，但每次存都整篇重寫，還是要有上限。
    static let maxGrowthPoints = 60

    /// 舊稿沒有紀錄：改動之前先叫，用留下來的版本補上。有紀錄了就什麼都不做。
    mutating func startGrowth() {
        guard growth == nil else {
            return
        }
        let points = inferredGrowth
        growth = points.isEmpty ? nil : points
    }

    /// 換上新的字之後叫。連著打的字十分鐘算一點，時間記第一下的：
    /// 記最後一下的話，連寫兩小時會一直併進同一點，線上就看不到。
    /// 全部刪光不記，不然線會掉到底。
    mutating func recordGrowth(isEdit: Bool, now: Date = Date()) {
        let characters = DictationStats.countCharacters(displayText)
        guard characters > 0 else {
            return
        }
        var points = growth ?? []
        var date = now
        let lastEdit = points.last.flatMap { $0.isEdit ? $0.date : nil }
        if isEdit, let lastEdit, now.timeIntervalSince(lastEdit) < Self.versionIntervalSeconds {
            date = lastEdit
            points.removeLast()
        }
        points.append(GrowthPoint(date: date, characters: characters, isEdit: isEdit))
        growth = Self.prunedGrowth(points)
    }

    /// 整理好的那份要被換掉、清掉之前叫：舊稿先補紀錄，整理過的那一次先數起來。
    /// 清掉之後模型與時間都是空的，那時才數就不知道以前整理過。
    mutating func noteReplacedDraft() {
        if draftText != nil {
            startGrowth()
        }
        if isPolished {
            extraPolishCount = (extraPolishCount ?? 0) + 1
        }
    }

    /// 超過上限就從中間隔一個抽一個，頭尾一定留：整條線的樣子還在。
    static func prunedGrowth(_ points: [GrowthPoint]) -> [GrowthPoint] {
        guard points.count > maxGrowthPoints else {
            return points
        }
        let lastIndex = points.count - 1
        return points.enumerated()
            .filter { $0.offset.isMultiple(of: 2) || $0.offset == lastIndex }
            .map(\.element)
    }

    /// 畫線用的：最後一點一定是現在的字數。
    var growthPoints: [GrowthPoint] {
        let points = growth ?? inferredGrowth
        let characters = DictationStats.countCharacters(displayText)
        guard points.last?.characters != characters else {
            return points
        }
        return points + [GrowthPoint(date: updatedAt, characters: characters, isEdit: true)]
    }

    /// 錄了幾段：自己那段加上補錄併進來的。數不出來回 0，畫面就不寫。
    var recordingCount: Int {
        guard !hasUncountedRecordings else {
            return 0
        }
        return addedRecordingCount + (hasOwnRecording ? 1 : 0)
    }

    /// 中途補錄幾次。
    var addedRecordingCount: Int {
        mergedRecordings?.count ?? 0
    }

    /// 整理過幾次：第一次、之後又整理的，加上每段補錄自己整理的那一次。
    var polishCount: Int {
        guard !hasUncountedRecordings else {
            return 0
        }
        return (isPolished ? 1 : 0) + (extraPolishCount ?? 0) + addedRecordingCount
    }

    /// 改寫來的也記了模型，但那是改寫，不是整理。舊的篇沒記時間，只有模型。
    private var isPolished: Bool {
        !isDerived && (polishedAt != nil || polishModel != nil)
    }

    /// 好幾篇合併出來的、2026-11-24 以前補錄過的：只知道接過，沒記接了幾段。
    private var hasUncountedRecordings: Bool {
        recordingsUncountedAt != nil || (combinedAt != nil && addedRecordingCount < 1)
    }

    /// 補錄接進來之前叫：接了之後就有一段數得到，看不出前面還有沒數到的。
    mutating func noteUncountedRecordings(now: Date = Date()) {
        if recordingsUncountedAt == nil, hasUncountedRecordings {
            recordingsUncountedAt = now
        }
    }

    /// 自己打的稿補錄之後也有長度，分不出開頭是不是錄的。整理過的一定是；
    /// 沒整理就補錄的，看第一點是不是在補錄之前、又不是人打的。
    private var hasOwnRecording: Bool {
        guard !isDerived, durationSeconds > 0 else {
            return false
        }
        guard let firstAdded = mergedRecordings?.first, !isPolished else {
            return true
        }
        guard let first = growth?.first else {
            return false
        }
        return !first.isEdit && first.date < firstAdded.mergedAt
    }

    /// 從留下來的東西推：AI 剛整理好的那份、每個版本、現在的字。
    /// 補錄會把新的一段也接進 `originalDraft`，字數對不上當時，接過的就不用它。
    private var inferredGrowth: [GrowthPoint] {
        var drafts = (versions ?? []).map { (date: $0.savedAt, text: $0.text) }
        if let originalDraft, originalDraft != draftText, combinedAt == nil {
            drafts.append((date: polishedAt ?? createdAt, text: originalDraft))
        }
        drafts.sort { $0.date < $1.date }
        // 剛留過版的話，最後一版就是現在這份。
        if drafts.last?.text != displayText {
            drafts.append((date: updatedAt, text: displayText))
        }
        let isTyped = draftText != nil && polishModel == nil && !isDerived
        return drafts.compactMap { draft in
            let characters = DictationStats.countCharacters(draft.text)
            guard characters > 0 else {
                return nil
            }
            return GrowthPoint(date: draft.date, characters: characters, isEdit: isTyped)
        }
    }
}
