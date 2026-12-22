/// 底部分頁列的三頁（2026-12-22 米：「介面還是改為ios原生選單」），順序照原本的左到右：文字稿｜錄音｜設定。
enum RootPage: Hashable {
    case transcripts
    case home
    case settings

    /// 從這頁切回錄音頁，要不要把待轉錄重新跑一輪。設定回來要：剛貼好金鑰要接著整理、剛清除所有資料要重算。
    /// 文字稿回來不要：剛按「取消」的那篇會被自動再送一次，多花一次錢。
    var restartsPendingRunOnReturn: Bool {
        self != .transcripts
    }
}
