import Foundation

/// 哪些留存錄音可以刪。純判斷，CI 測得到；刪了救不回來，拿不準的一律留著。
/// - 有文字稿的篇：文字稿存好滿 7 天，或空間剩不到 1 GB。
/// - 只有口語稿的篇（2026-12-21）：不同意送 AI 才刪，從口語稿存好、不同意兩個時間裡較晚的起算滿 7 天，
///   空間不夠也不提早。還沒問、同意了但沒整理成功、口語稿是空白的都不刪。
/// - 補錄併進來的（`mergedRecordings`）跟著原篇走，最早從併入那時起算。
///   原篇在垃圾桶就照 2026-11-24 定的：併入滿 7 天，或空間不夠。
/// - 補錄過的篇，哪一段一個字都沒轉出來就留哪一段，有沒有文字稿都一樣（垃圾桶裡的除外）。
///   這一版以前補錄的沒記轉出幾個字：只有口語稿的留著，有文字稿的照舊。
/// - 找不到是哪一篇的：確定那篇真的刪了才刪（`deletesOrphans`），不然留著。
/// - 設了一直留著：只有那篇真的刪了才刪。
extension RetainedRecordings {
    /// 補錄的那一段錄音，跟它併進去的原篇。
    private struct MergedClaim {
        let owner: Transcript
        let recording: MergedRecording
        let isOwnerTrashed: Bool
    }

    private struct Conditions {
        let busy: Set<String>
        let keepsForever: Bool
        let declinedAt: Date?
        let now: Date
        let isLowOnSpace: Bool

        func allowsDeletingRecording(of transcript: Transcript) -> Bool {
            guard !keepsForever else {
                return false
            }
            guard transcript.draftText != nil else {
                return hasWords(transcript.transcribedCharacters) && isRawOnlyExpired(transcript)
            }
            // 補錄過才記得出自己那段是空的；沒補錄過的照舊。
            guard transcript.combinedAt == nil || transcript.ownRecordingCharacters != 0 else {
                return false
            }
            return isLowOnSpace || isOld(since: transcript.polishedAt ?? transcript.updatedAt)
        }

        /// 原篇正在整理、重新轉錄時，補錄的也不刪。
        func allowsDeletingMerged(_ claim: MergedClaim) -> Bool {
            let owner = claim.owner
            let recording = claim.recording
            guard !keepsForever, !busy.contains(owner.id.uuidString) else {
                return false
            }
            guard !claim.isOwnerTrashed else {
                return isLowOnSpace || isOld(since: recording.mergedAt)
            }
            guard owner.draftText != nil else {
                return hasWords(recording.characters) && isRawOnlyExpired(owner)
                    && isOld(since: recording.mergedAt)
            }
            guard recording.characters != 0 else {
                return false
            }
            // 放了很久才整理好的：從整理好那時起算，不會一整理完就刪。
            let start = max(recording.mergedAt, owner.polishedAt ?? recording.mergedAt)
            return isLowOnSpace || isOld(since: start)
        }

        /// 確定有轉出字。不知道的（nil）當作沒有，錄音留著。
        private func hasWords(_ characters: Int?) -> Bool {
            (characters ?? 0) > 0
        }

        /// 口語稿存好的時間看 `updatedAt`：重轉、補錄、改標題都會往後延，只會晚刪不會早刪。
        private func isRawOnlyExpired(_ transcript: Transcript) -> Bool {
            guard let declinedAt, !Transcript.isBlank(transcript.rawText) else {
                return false
            }
            return isOld(since: max(declinedAt, transcript.createdAt, transcript.updatedAt))
        }

        /// 手機時間往回調過，起算點會在未來：差是負的，不刪。
        private func isOld(since start: Date) -> Bool {
            now.timeIntervalSince(start) >= RetainedRecordings.keepAfterPolishSeconds
        }
    }

    /// 一個錄音可能同時對得上自己那篇和原篇（併好了、獨立那篇刪不掉）：每一篇都說可以才刪。
    static func idsToDelete(
        retainedIDs: [UUID],
        transcripts: [Transcript],
        trashed: [Transcript] = [],
        trashedIDs: Set<UUID> = [],
        busy: Set<String> = [],
        deletesOrphans: Bool,
        keepsForever: Bool = false,
        declinedAt: Date? = nil,
        now: Date,
        availableBytes: Int64?
    ) -> [UUID] {
        let conditions = Conditions(
            busy: busy,
            keepsForever: keepsForever,
            declinedAt: declinedAt,
            now: now,
            isLowOnSpace: availableBytes.map { $0 < lowSpaceBytes } ?? false
        )
        let byID = Dictionary(
            transcripts.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let claims = mergedClaims(in: transcripts, isTrashed: false)
            .merging(mergedClaims(in: trashed, isTrashed: true), uniquingKeysWith: +)
        return retainedIDs.filter { id in
            let own = byID[id]
            let merged = claims[id] ?? []
            // 自己那篇在垃圾桶：放回來時錄音要還在。
            guard own != nil || !trashedIDs.contains(id) else {
                return false
            }
            guard own != nil || !merged.isEmpty else {
                return deletesOrphans
            }
            let ownAllows = own.map { conditions.allowsDeletingRecording(of: $0) } ?? true
            return ownAllows && merged.allSatisfy { conditions.allowsDeletingMerged($0) }
        }
    }

    private static func mergedClaims(
        in owners: [Transcript],
        isTrashed: Bool
    ) -> [UUID: [MergedClaim]] {
        var claims: [UUID: [MergedClaim]] = [:]
        for owner in owners {
            for recording in owner.mergedRecordings ?? [] {
                let claim = MergedClaim(
                    owner: owner,
                    recording: recording,
                    isOwnerTrashed: isTrashed
                )
                claims[recording.id, default: []].append(claim)
            }
        }
        return claims
    }
}
