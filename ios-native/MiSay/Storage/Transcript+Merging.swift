import Foundation

/// 接著錄併進來的一段錄音：留存檔名是那一段的 id。留多久跟著原篇（`RetainedRecordings+Rules`）。
struct MergedRecording: Codable, Hashable {
    let id: UUID
    let mergedAt: Date
    /// 併入那時這段錄音轉出幾個字（2026-12-21）：0 是一個字都沒轉出來，錄音不准清。以前併的是 nil。
    var characters: Int?
}

/// 2026-11-24：同一篇被兩邊改到時怎麼合，都是純判斷。
extension Transcript {
    /// 接著錄接回來之前叫：獨立那一篇會刪掉，它的錄音和漏字提示改記在這篇上。
    /// 口語稿一律接在最後面，所以段號接在這篇後面數。
    /// 接完口語稿就分不出哪段是空的，所以兩邊各轉出幾個字要在接之前記。
    mutating func adoptRecording(of added: Transcript, now: Date = Date()) {
        ownRecordingCharacters = transcribedCharacters
        let own = MergedRecording(
            id: added.id,
            mergedAt: now,
            characters: added.transcribedCharacters
        )
        mergedRecordings = (mergedRecordings ?? []) + (added.mergedRecordings ?? []) + [own]
        let offset = segmentCount
        let missing = (added.possiblyMissingSegments ?? []).map { $0 + offset }
        if !missing.isEmpty {
            possiblyMissingSegments = (possiblyMissingSegments ?? []) + missing
        }
    }

    /// 這篇自己那段錄音（不含補錄的）轉出幾個字，空白不算。這一版以前就補錄過的看不出來，是 nil。
    var transcribedCharacters: Int? {
        guard combinedAt == nil else {
            return ownRecordingCharacters
        }
        return rawText.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    /// 這篇只有口語稿時，補錄那段的文字稿不接。人改過的字口語稿裡沒有，留一版，不會不見。
    mutating func keepEditedDraft(of added: Transcript) {
        guard let text = added.draftText, text != added.originalDraft, !Self.isBlank(text) else {
            return
        }
        versions = Self.prunedVersions((versions ?? []) + [DraftVersion(text: text)])
    }

    /// 這篇只有口語稿時在游標處插一段：插在口語稿裡，文字稿照樣空著。
    /// 找不到位置就接在最後面，回 false。插在中間的話，做到一半的塊跟口語稿對不上了，從頭整理；
    /// 走芋音伺服器做的（`tidyRound`）留住插入點前面那幾塊，不重扣。
    mutating func insertRaw(_ other: Transcript, at point: InsertionPoint) -> Bool {
        let inserted = point.inserting(other.rawText, into: rawText)
        append(other)
        guard let inserted else {
            return false
        }
        rawText = inserted
        keepTidiedPrefix()
        return true
    }

    /// 時間對照表一段一列；接著錄過的沒有，照長度估。
    private var segmentCount: Int {
        let estimate = durationSeconds / Double(WAVSegmenter.targetSegmentSeconds)
        return timeline?.count ?? Int(estimate.rounded(.up))
    }

    /// 流水手上是開始整理時的那份，存之前把人在這段時間改的換成存檔裡最新的。
    /// 存檔裡的文字稿要被換掉，先留一版。
    /// `growth`、`extraPolishCount` 不換：手上這份是從存檔接著記的，換回去這次整理就沒記到。
    mutating func keepUserFields(from stored: Transcript) {
        var kept = stored
        if stored.draftText != draftText {
            kept.keepVersion()
        }
        title = stored.title
        tags = stored.tags
        goalCharacters = stored.goalCharacters
        publishedAt = stored.publishedAt
        rewrites = stored.rewrites
        mergedRecordings = stored.mergedRecordings
        ownRecordingCharacters = stored.ownRecordingCharacters
        recordingsUncountedAt = stored.recordingsUncountedAt
        trashedAt = stored.trashedAt
        versions = kept.versions
    }

    /// 同一篇有兩份（匯入過舊備份、刪兩次）：正文用最後改的那份，另一份的字留成一版。
    func combined(with other: Transcript, now: Date = Date()) -> Transcript {
        let isOtherNewer = other.updatedAt > updatedAt
        var newer = isOtherNewer ? other : self
        let older = isOtherNewer ? self : other
        let known = Set((newer.versions ?? []).map(\.id))
        var kept = (newer.versions ?? []) + (older.versions ?? []).filter { !known.contains($0.id) }
        kept.sort { $0.savedAt < $1.savedAt }
        let text = older.displayText
        if !Self.isBlank(text), text != newer.displayText {
            kept.append(DraftVersion(savedAt: now, text: text))
        }
        newer.versions = kept.isEmpty ? nil : Self.prunedVersions(kept)
        let ownRecordings = newer.mergedRecordings ?? []
        let missing = (older.mergedRecordings ?? []).filter { !ownRecordings.contains($0) }
        let recordings = ownRecordings + missing
        newer.mergedRecordings = recordings.isEmpty ? nil : recordings
        newer.ownRecordingCharacters = newer.ownRecordingCharacters ?? older.ownRecordingCharacters
        newer.recordingsUncountedAt = newer.recordingsUncountedAt ?? older.recordingsUncountedAt
        // 成長紀錄跟著正文那份走，兩份混在一起線會上下跳；那份沒記過才用另一份的。
        if newer.growth == nil {
            newer.growth = older.growth
            newer.extraPolishCount = older.extraPolishCount
        }
        return newer
    }
}
