import Foundation

/// 方塊 M5 的一篇：口語稿一定有（轉錄完就落地），文字稿潤飾成功才有。
/// 欄位對應 PRD「一篇的資料結構（口語稿、文字稿、時間、長度、用的模型）」。
/// Hashable 給 D6「打開這篇」用 `navigationDestination(item:)` 推頁。
struct Transcript: Codable, Identifiable, Hashable {
    let id: UUID
    let createdAt: Date
    /// K3 接著錄之後會加長，所以是 var。
    var durationSeconds: Double
    /// 口語稿：語音直接轉出來的那份（詞彙表）。
    var rawText: String
    /// 文字稿：潤飾後的那份；還沒潤飾或潤飾失敗時是 nil。
    var draftText: String?
    /// 潤飾用的模型名稱（F4 要讓歷史看得出來）。
    var polishModel: String?
    /// 潤飾方式的 `PolishStyle.rawValue`（2026-11-08 加）。存字串不存列舉：哪天認不得的值，
    /// 這篇照樣讀得出來，不會被當成壞檔搬走。舊的篇沒有這欄，是 nil。
    var polishStyle: String?
    /// 潤飾剛出來、還沒被人改過的那份文字稿（2026-11-08 加）。自動詞彙要拿它跟
    /// `draftText` 比，看人改了哪裡。改字只動 `draftText`，這欄不動；舊的篇沒有這欄，是 nil。
    var originalDraft: String?
    /// 上次認字看到哪（2026-11-08 加）：看過的那份文字稿。下次只比它跟現在的，同一處修改不會看兩次。
    var learnedDraft: String?
    /// 轉錄回來字數少得不像那段講的話量、重送一次還是少的段（從 1 數，S2-2）。沒有就是 nil。
    var possiblyMissingSegments: [Int]?
    /// 長稿潤飾做到一半時已經好的那幾塊（S2-3）。全部好了接成 `draftText`，這欄清成 nil。
    var polishedChunks: [String]?
    /// 文字稿存好的時間（S2-5）：留存錄音從這時起再留 7 天。舊的篇沒有這欄，用 `updatedAt`。
    var polishedAt: Date?
    /// 最後一次接著錄的時間（K3）：有值就是好幾段錄音接起來的，留存錄音只對得上第一段，
    /// 不給「從錄音重新轉錄」、不給播原音。（用時間不用可選的布林：規矩不准。）
    var combinedAt: Date?
    /// 錄音中標的重點，第幾秒（K6）。沒標過是 nil。
    var marks: [Double]?
    /// 口語稿每段在錄音裡的起訖秒數與字數（2026-11-15，聽原音跟讀用）。舊的篇、接著錄過的篇是 nil。
    var timeline: [TimelineSpan]?
    /// 這篇想寫到幾個字（2026-11-15，寫長文用）。沒設是 nil。
    var goalCharacters: Int?
    /// 改之前的樣子，舊的在前，最多 `maxVersions` 版（`DraftVersion.swift`）。沒留過是 nil。
    var versions: [DraftVersion]?
    /// 2026-11-24 以前改寫存下來的那幾份，舊的在前（W1）；之後改寫的都是自己一篇（`sourceID`）。沒有是 nil。
    var rewrites: [TranscriptRewrite]?
    /// 使用者加的標籤（W6），清單可以照標籤篩。沒加過是 nil。
    var tags: [String]?
    /// 文章標題（2026-11-24 主力編輯器）。沒取是 nil。畫面與匯出都看它，不看正文第一行。
    var title: String?
    /// 標成已發布的時間（2026-11-24）。nil 是草稿。（用時間不用可選的布林：規矩不准。）
    var publishedAt: Date?
    /// 這篇是從哪一篇來的、怎麼來的（2026-11-24）：改寫的存 `RewriteKind.rawValue`，
    /// 拆出來的存 `Transcript.splitKind`。都不是就是 nil。
    var sourceID: UUID?
    var sourceKind: String?
    /// 改寫時多打的補充要求（2026-11-24）。沒打、不是改寫來的是 nil。
    var sourceInstruction: String?
    /// 接著錄併進來的錄音（2026-11-24）：那幾個留存檔歸這篇管。沒併過是 nil。
    var mergedRecordings: [MergedRecording]?
    /// 第一次補錄之前，這篇自己那段錄音轉出幾個字（2026-12-21，`Transcript+Merging`）。
    /// 沒補錄過的看 `rawText`，這欄是 nil；這一版以前補錄的也是 nil，等於不知道。
    var ownRecordingCharacters: Int?
    /// 丟進垃圾桶的時間（2026-11-24）。不在垃圾桶是 nil。
    var trashedAt: Date?
    /// 這篇一路長到幾個字（2026-12-20，`Transcript+Growth`）。以前的篇沒有，第一次要記時用版本紀錄補。
    var growth: [GrowthPoint]?
    /// 第一次整理之後又整理過幾次（2026-12-20）：再整理、從錄音重轉。沒有是 nil。
    var extraPolishCount: Int?
    /// 補錄之前就已經數不出錄了幾段（2026-12-20：好幾篇合併來的、很早以前補錄過的）。之後再補錄也不寫段數。
    var recordingsUncountedAt: Date?
    /// 上次改字改到哪（2026-12-20，打開時捲回那裡）。整篇換成新整理的就清掉；沒改過是 nil。
    var lastEditPoint: InsertionPoint?
    /// 走芋音伺服器整理到一半的那一輪（2026-12-25，讀寫走 `Transcript+Tidy` 的 `tidyRound`）。
    var savedTidyRound: SavedTidyRound?
    /// 「再整理一次」做到一半的塊：全部做完之前文字稿不動，先放這裡。
    var savedRepolishRound: SavedTidyRound?
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        durationSeconds: Double,
        rawText: String,
        draftText: String? = nil,
        polishModel: String? = nil,
        polishStyle: String? = nil,
        originalDraft: String? = nil,
        learnedDraft: String? = nil,
        possiblyMissingSegments: [Int]? = nil,
        polishedChunks: [String]? = nil,
        polishedAt: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.rawText = rawText
        self.draftText = draftText
        self.polishModel = polishModel
        self.polishStyle = polishStyle
        self.originalDraft = originalDraft
        self.learnedDraft = learnedDraft
        self.possiblyMissingSegments = possiblyMissingSegments
        self.polishedChunks = polishedChunks
        self.polishedAt = polishedAt
        self.updatedAt = updatedAt
    }

    /// 畫面與複製用的那份：有文字稿用文字稿，沒有就先用口語稿。
    var displayText: String {
        draftText ?? rawText
    }

    /// 潤飾成功：文字稿與原稿一起換成這份，記下模型與潤飾方式。
    mutating func applyPolish(_ draft: String, model: String, style: PolishStyle) {
        noteReplacedDraft()
        draftText = draft
        originalDraft = draft
        learnedDraft = draft
        polishModel = model
        polishStyle = style.rawValue
        polishedChunks = nil
        clearTidyRounds()
        lastEditPoint = nil
        polishedAt = Date()
        updatedAt = Date()
        recordGrowth(isEdit: false)
    }

    /// 從錄音重新轉錄（S2-5）：換成新的口語稿，文字稿與跟它有關的欄位全部清掉，等重新潤飾。
    mutating func replaceRawText(
        _ text: String,
        possiblyMissing: [Int]?,
        timeline newTimeline: [TimelineSpan]? = nil
    ) {
        noteReplacedDraft()
        rawText = text
        timeline = newTimeline
        possiblyMissingSegments = possiblyMissing
        draftText = nil
        originalDraft = nil
        learnedDraft = nil
        polishedChunks = nil
        clearTidyRounds()
        lastEditPoint = nil
        polishModel = nil
        polishStyle = nil
        polishedAt = nil
        updatedAt = Date()
    }

    /// K3 接著錄：另一篇接在這篇後面，中間空一行。這篇原本的字一個都不動。
    /// 原稿與學過的那份也一起接，之後比對「改了哪裡」才不會把接上去的那段當成修改。
    /// 這篇還沒有文字稿就只接口語稿，補錄那段整理好了也一樣：寫進文字稿會被當成整理過，
    /// 之後不給整理，錄音 7 天後也會被清掉。接完由流水整篇整理（`finishPolished`）。
    mutating func append(_ other: Transcript) {
        rawText = Self.joined(rawText, other.rawText)
        if let ownDraft = draftText {
            let ownOriginal = originalDraft ?? ownDraft
            let ownLearned = learnedDraft ?? ownOriginal
            let otherDraft = other.draftText ?? other.rawText
            let otherOriginal = other.originalDraft ?? otherDraft
            draftText = Self.joined(ownDraft, otherDraft)
            originalDraft = Self.joined(ownOriginal, otherOriginal)
            learnedDraft = Self.joined(ownLearned, other.learnedDraft ?? otherOriginal)
            adoptUntidied(of: other)
        } else {
            keepEditedDraft(of: other)
        }
        // 接上去那段的重點，秒數接在這篇後面算。
        let shifted = (other.marks ?? []).map { $0 + durationSeconds }
        if !shifted.isEmpty {
            marks = (marks ?? []) + shifted
        }
        durationSeconds += other.durationSeconds
        // 接上去之後留著的錄音只對得上第一段，時間對照表跟著作廢。
        timeline = nil
        combinedAt = Date()
        updatedAt = Date()
    }

    /// 2026-11-09 打字時在游標處接著錄：文字稿、原稿、學過的那份各自照前後文找位置插進去，
    /// 原稿和學過的那份也插在同一處，之後比對「改了哪裡」才不會把插進去的那段當成修改。
    /// 口語稿跟文字稿的字對不上，找不到位置，照錄的順序接在最後面；重點秒數、長度照接著錄的算法。
    /// 文字稿找不到位置（等的時候那附近被改掉了）就整段照舊接在最後面，回 false 讓畫面講一聲。
    /// 這篇還沒有文字稿時，人看到的就是口語稿，照游標插在口語稿裡（`insertRaw`）。
    mutating func insert(_ other: Transcript, at point: InsertionPoint) -> Bool {
        guard let ownDraft = draftText else {
            return insertRaw(other, at: point)
        }
        let ownOriginal = originalDraft ?? ownDraft
        let ownLearned = learnedDraft ?? ownOriginal
        let otherDraft = other.draftText ?? other.rawText
        let otherOriginal = other.originalDraft ?? otherDraft
        let otherLearned = other.learnedDraft ?? otherOriginal
        guard let insertedDraft = point.inserting(otherDraft, into: ownDraft) else {
            append(other)
            return false
        }
        append(other)
        draftText = insertedDraft
        originalDraft = point.inserting(otherOriginal, into: ownOriginal)
            ?? Self.joined(ownOriginal, otherOriginal)
        learnedDraft = point.inserting(otherLearned, into: ownLearned)
            ?? Self.joined(ownLearned, otherLearned)
        tidyRound?.followedAt = Date()
        return true
    }

    /// 合併至少要兩篇（W6）。
    static let minimumMergeCount = 2

    /// W6：好幾篇照錄的時間接成新的一篇（舊的在前），原本那幾篇不動。少於兩篇回 nil。
    /// 接法跟「接著錄」同一套（`append`），所以重點秒數照樣往後接、標成好幾段接起來的。
    static func merged(_ transcripts: [Transcript], at date: Date = Date()) -> Transcript? {
        let ordered = transcripts.sorted { $0.createdAt < $1.createdAt }
        guard ordered.count >= minimumMergeCount, let first = ordered.first else {
            return nil
        }
        let firstDraft = first.draftText ?? first.rawText
        var merged = Transcript(
            createdAt: date,
            durationSeconds: first.durationSeconds,
            rawText: first.rawText,
            draftText: firstDraft,
            polishModel: first.polishModel,
            polishStyle: first.polishStyle,
            originalDraft: first.originalDraft ?? firstDraft
        )
        merged.marks = first.marks
        for other in ordered.dropFirst() {
            merged.append(other)
        }
        // 新的一篇從現在算起：原本那幾篇還沒學的修改留給它們自己學，這篇不再學一次。
        merged.learnedDraft = merged.draftText
        // 還沒整理的那幾塊也留在原本那幾篇接著做，兩邊都做會扣兩次。
        merged.clearTidyRounds()
        let tags = Self.tagsInUse(ordered)
        merged.tags = tags.isEmpty ? nil : tags
        merged.updatedAt = date
        return merged
    }

    /// 這些篇用過的標籤，不重複（不分大小寫），照字排。
    static func tagsInUse(_ transcripts: [Transcript]) -> [String] {
        var seen = Set<String>()
        var tags: [String] = []
        let allTags = transcripts.flatMap { $0.tags ?? [] }
        for tag in allTags where seen.insert(tag.lowercased()).inserted {
            tags.append(tag)
        }
        return tags.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// 刪光了回到 nil，跟沒改寫過的篇存起來一樣。
    mutating func removeRewrite(id: UUID) {
        let remaining = (rewrites ?? []).filter { $0.id != id }
        rewrites = remaining.isEmpty ? nil : remaining
        updatedAt = Date()
    }

    /// 前面是空的（新文稿還沒寫就接著錄）就不多空兩行。
    private static func joined(_ first: String, _ second: String) -> String {
        first.isEmpty ? second : first + "\n\n" + second
    }

    /// 有沒有還沒看過的修改：從上次看到的（沒看過就是原稿）到現在的文字稿有變。
    /// 舊的篇沒有原稿，比不出改了哪裡，不算。
    /// 2026-12-09 起改寫來的、拆出來的篇也算：聽錯的名字會跟著進改寫稿，在那裡改對一樣要記。
    /// 換說法的修改由認詞那邊比讀音擋掉（`CorrectedWords`）。
    var unlearnedEdit: (from: String, to: String)? {
        guard let draftText, let baseline = learnedDraft ?? originalDraft, baseline != draftText
        else {
            return nil
        }
        return (baseline, draftText)
    }
}
