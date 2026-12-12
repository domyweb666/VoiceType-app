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
        APIKeyStore(.claude).upgradeAccessibility()
        APIKeyStore(.openAI).upgradeAccessibility()
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        RecordingActivityPresenter.shared.endLeftovers()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(transcriptionQueue)
                .environment(recorder)
                // 2026-12-10 米：「改成紅黑色系」：整個 App 固定深色（黑底紅字），設定不再給選外觀。
                // 套在視窗上，彈出來的面板、鍵盤也一起黑；要等第一個畫面出來、視窗在了才套得上。
                .onAppear { Appearance.dark.apply() }
        }
    }
}
