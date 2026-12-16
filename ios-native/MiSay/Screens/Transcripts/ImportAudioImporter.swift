import SwiftUI

/// 匯入音檔（K7）：從「檔案」選一個音檔，轉好放進待轉錄，有網路、有金鑰時自己整理。
/// 2026-12-16 文字稿頁右上加了「錄音 ›」，這顆收進「⋯」選單（換頁方案：先選匯入錄音）。
/// 選單關掉時裡面的鈕就不在了，選檔畫面要掛在清單頁上，所以這裡只管選檔與講結果，不畫鈕。
struct ImportAudioImporter: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(TranscriptionQueue.self) private var queue
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.audio]) { result in
                guard case let .success(url) = result else {
                    return
                }
                Task { message = await Self.importAndStart(url, queue: queue) }
            }
            .alert(
                message ?? "",
                isPresented: Binding(
                    get: { message != nil },
                    set: { isShown in
                        if !isShown {
                            message = nil
                        }
                    }
                )
            ) {
                Button("好") {}
            }
    }

    /// 從「檔案」選的、從語音備忘錄分享進來的，都走這裡。回要跟使用者講的那句。
    /// 轉檔放背景：一小時的 Podcast 要十幾秒，放在畫面那條線上會卡住，冷啟動時還可能被系統殺掉。
    @MainActor
    static func importAndStart(_ url: URL, queue: TranscriptionQueue) async -> String {
        let imported = await Task.detached(priority: .userInitiated) {
            try? AudioImport.importAudio(from: url)
        }.value
        guard imported != nil else {
            return "這個檔讀不出聲音，換一個試試。原本的檔沒有動。"
        }
        queue.startPendingRun()
        return "收進待轉錄了。有網路、有金鑰時會自己整理。"
    }
}
