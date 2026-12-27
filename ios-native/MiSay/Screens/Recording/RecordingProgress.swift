/// 這一筆整理到哪了，只收流水真的回報得到的：轉到第幾段、是不是在潤飾。
/// 半頁面板畫成兩排格子；首頁地平線（2026-12-27 米：「用 E 地平線」）換算成弧線走到幾成。純判斷，有測試。
struct RecordingProgress: Equatable {
    /// 「轉成文字」一段一格。
    let cells: [RecordingResultView.ProgressCell]
    /// 「第 2／3 段」；只有一段時是 nil。
    let segment: String?
    let isPolishing: Bool

    var isTranscribed: Bool {
        cells.allSatisfy { $0 == .done }
    }

    /// 弧線走到幾成：每一段算一份，潤飾也算一份。正在做的那份不知道做了幾成，不算進去，
    /// 所以潤飾中停在最後一份之前，不假裝在走。
    var share: Double {
        let doneCount = cells.filter { $0 == .done }.count
        return Double(doneCount) / Double(cells.count + 1)
    }

    var transcriptionDetail: String? {
        isTranscribed ? "轉好了" : segment
    }

    var polishDetail: String {
        isPolishing ? "潤飾中" : "轉完才開始"
    }

    /// 圓裡的大字：現在在做哪一步。
    var stepTitle: String {
        isPolishing ? "潤飾中" : "轉成文字"
    }

    var stepDetail: String? {
        isTranscribed ? "文字已經轉好了" : segment
    }

    /// 流水做完到畫面換成結局中間會先歸零一下：只往前走，弧線才不會突然縮回去。
    func advanced(to newer: RecordingProgress) -> RecordingProgress {
        newer.share >= share ? newer : self
    }
}
