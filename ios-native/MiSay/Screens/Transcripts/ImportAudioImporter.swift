import SwiftUI

/// 匯入音檔（K7）：從「檔案」選一個音檔，轉好放進「還沒決定的錄音」，按了「整理」才送。
/// 鈕在文字稿頁右上（米 2026-12-16：「維持原樣右上三顆」），選檔畫面與結果掛在清單頁上，這裡不畫鈕。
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

    /// 2026-12-25：匯入的也先不送。分享時可能點錯檔，跟自己錄的一樣按了「整理」才送給 AI。
    static let importedNote = "收好了，放在錄音頁右上的「還沒決定」。按「整理」才會送給 AI。"

    /// 從「檔案」選的、從語音備忘錄分享進來的，都走這裡。回要跟使用者講的那句。
    /// 轉檔放背景：一小時的 Podcast 要十幾秒，放在畫面那條線上會卡住，冷啟動時還可能被系統殺掉。
    @MainActor
    static func importAndStart(_ url: URL, queue: TranscriptionQueue) async -> String {
        let imported = await Task.detached(priority: .userInitiated) {
            try? AudioImport.importAudio(from: url)
        }.value
        guard let imported else {
            return "這個檔讀不出聲音，換一個試試。原本的檔沒有動。"
        }
        queue.startPreview(recordingAt: imported)
        return importedNote
    }
}
