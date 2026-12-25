import SwiftUI

extension View {
    /// 掛在最外層一次：打開芋音、回到前景時把訂閱、點數、到期通知對一次；點了到期通知就叫 `onOpenStatus`。
    func plusUpkeep(onOpenStatus: @escaping () -> Void) -> some View {
        modifier(PlusUpkeep(onOpenStatus: onOpenStatus))
    }
}

private struct PlusUpkeep: ViewModifier {
    let onOpenStatus: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(Recorder.self) private var recorder: Recorder?

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active {
                    Task { await PlusStore.shared.refreshAll() }
                }
            }
            // 冷啟動時通知在畫面出來前就到了，所以要看一次起始值。
            .onChange(of: NotificationRouter.shared.opensPlus, initial: true) { _, opens in
                if opens {
                    openStatus()
                }
            }
    }

    /// 等問完有沒有訂閱才換頁。正在錄音、有人要開錄就不換，首頁狀態條這幾天照樣會講。
    private func openStatus() {
        NotificationRouter.shared.opensPlus = false
        let store = PlusStore.shared
        guard store.route == .server else {
            return
        }
        Task {
            await store.ready()
            guard recorder?.isRecording != true, RecordingLauncher.shared.request == nil else {
                return
            }
            onOpenStatus()
        }
    }
}
