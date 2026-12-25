import SwiftUI

/// 付費頁與機型不支援頁最上面：左邊關閉、右邊恢復購買。買或恢復到一半，右邊換成轉圈，按不到第二次。
struct PlusSheetToolbar: ToolbarContent {
    let isBusy: Bool
    let onClose: () -> Void
    let onRestore: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("關閉", systemImage: "xmark", action: onClose)
        }
        ToolbarItem(placement: .topBarTrailing) {
            if isBusy {
                ProgressView()
            } else {
                Button("恢復購買", action: onRestore)
            }
        }
    }
}
