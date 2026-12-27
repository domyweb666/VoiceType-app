import SwiftUI
import UserNotifications
import VeggieKit

@main
struct MiSayApp: App {
    /// 整個 App 只有一條待轉錄流水（片 D5）：首頁自動續轉與錄音面板共用，`inFlight` 才擋得住重送。
    @State private var transcriptionQueue = TranscriptionQueue()
    /// 錄音狀態也放這層（組塊 S）：不跟著面板消失，撿回救回檔時問得到它在不在錄。
    @State private var recorder = Recorder()

    init() {
        // 排最前面：後面的程式會寫入資料，晚一步就分不出是不是全新安裝。
        UpdateNoticeModel.misay.launch(hasUsedBefore: UpdateNoticeModel.hasUsedMiSayBefore)
        APIKeyStore(.claude).upgradeAccessibility()
        APIKeyStore(.openAI).upgradeAccessibility()
        // 以前同意的是直接送給 Claude，不算同意經過芋音伺服器，要趕在任何字送出去之前收掉。
        AIConsentRoute.dropOutdatedConsent(for: PlusStore.shared.route)
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        RecordingActivityPresenter.shared.endLeftovers()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(transcriptionQueue)
                .environment(recorder)
                // 2026-12-15 米選「E 紙白配紅」：整個 App 固定淺色，不跟系統，設定不給選外觀。
                // 套在視窗上，彈出來的面板、鍵盤也一起淺；要等第一個畫面出來、視窗在了才套得上。
                .onAppear { Appearance.light.apply() }
        }
    }
}
