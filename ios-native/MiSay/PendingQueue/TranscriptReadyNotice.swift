import UIKit
import UserNotifications

/// 方塊 M2：「文字稿好了」通知（S4-3）。整篇潤飾存好、而且使用者不在米說畫面上時才發；點了打開那篇。
/// 2026-12-20：沒同意送 AI 的人，轉成口語稿就發，字不說「整理好了」。
/// 鎖定畫面看得到通知，所以只講長度，不放任何一個講過的字。沒有通知權限時送不出去也不會出錯。
struct TranscriptReadyNotice {
    static let transcriptIDKey = "transcriptID"
    static let title = "文字稿好了"
    static let rawTitle = "口語稿好了"

    static func body(durationSeconds: Double) -> String {
        let minutes = Int((durationSeconds / 60).rounded())
        return minutes < 1 ? "剛才那段整理好了，點開看。" : "\(minutes) 分鐘那段整理好了，點開看。"
    }

    static func rawBody(durationSeconds: Double) -> String {
        let minutes = Int((durationSeconds / 60).rounded())
        return minutes < 1 ? "剛才那段轉成文字了，點開看。" : "\(minutes) 分鐘那段轉成文字了，點開看。"
    }

    @MainActor
    func post(for transcript: Transcript, isPolished: Bool) {
        guard UIApplication.shared.applicationState != .active else {
            return
        }
        let content = UNMutableNotificationContent()
        let seconds = transcript.durationSeconds
        content.title = isPolished ? Self.title : Self.rawTitle
        content.body = isPolished
            ? Self.body(durationSeconds: seconds)
            : Self.rawBody(durationSeconds: seconds)
        content.sound = .default
        content.userInfo = [Self.transcriptIDKey: transcript.id.uuidString]
        let request = UNNotificationRequest(
            identifier: "org.domyweb.misay.ready.\(transcript.id.uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}

extension TranscriptionQueue {
    /// 還在等著接回去的那段，通知點下去要打開的是原本那篇：獨立那一篇等一下就併掉了。
    /// `isPolished` 是 false：沒同意送 AI，只轉成了口語稿。
    func postReadyNotice(for finished: Transcript, isPolished: Bool) {
        // 整理到一半被丟進垃圾桶：點通知也打不開，不發。
        guard finished.trashedAt == nil else {
            return
        }
        let waiting = waitingAppends.first { $0.addedID == finished.id }?.target
        guard let pendingTarget = waiting ?? appendTargetsByTranscript[finished.id] else {
            TranscriptReadyNotice().post(for: finished, isPolished: isPolished)
            return
        }
        let stored = (try? store.loadAll())?.transcripts ?? []
        let target = stored.first { $0.id == pendingTarget.transcriptID }
        TranscriptReadyNotice().post(for: target ?? finished, isPolished: isPolished)
    }
}
