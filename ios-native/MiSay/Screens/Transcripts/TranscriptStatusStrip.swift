import SwiftUI

/// 詳情頁底下那一行（首次體驗檔詳情狀態表）：整理中、整理失敗、存不進去、沒有文字、已複製。
/// 一次只顯示一種，優先順序在 `kind(...)`（可能漏字排最後，S2-2）；長相交給共用的 `StatusStrip`（2026-11-07 統一風格）。
/// 2026-11-08 重新潤飾拿掉了，整理只發生在還沒有文字稿的篇，失敗那句只剩一種。
struct TranscriptStatusStrip: View {
    enum Kind: Equatable {
        case hidden
        case polishing
        case polishFailed
        case saveFailed
        case titleSaveFailed
        case empty
        case copied
        /// 一下就收的一句話（K2 存成 Markdown 的結果）。
        case note(String)
        /// 這次整理改了多少，停三秒自己收（2026-12-20）。
        case recap(PolishRecap)
        /// 額度用完只整理好前段，後面還有幾個字是口語稿（2026-12-25）。
        case untidied(Int)
        /// 改寫稿有幾個數字少了原篇的「大概、左右、不到」（2026-12-22）。
        case lostHedges(Int)
        /// 轉錄時字數少得不對勁的段（從 1 數，S2-2）。
        case possiblyMissing([Int])
    }

    let kind: Kind
    let onCancel: () -> Void
    let onRetry: () -> Void
    let onOpenRecap: () -> Void
    let onOpenHedges: () -> Void

    /// 一次只講一件事，照這個順序：正在整理 > 整理失敗 > 存不進去（正文、標題）> 沒有文字 > 剛複製 > 一句話 > 這次的小結 > 還沒整理的後段 > 數字核對。
    static func kind(
        isPolishing: Bool,
        polishFailed: Bool,
        saveFailed: Bool,
        titleSaveFailed: Bool = false,
        isEmpty: Bool = false,
        showsCopied: Bool = false,
        note: String? = nil,
        recap: PolishRecap? = nil,
        untidied: Int = 0,
        lostHedges: Int = 0,
        possiblyMissing: [Int] = []
    ) -> Kind {
        if isPolishing {
            return .polishing
        }
        if polishFailed {
            return .polishFailed
        }
        if saveFailed {
            return .saveFailed
        }
        if titleSaveFailed {
            return .titleSaveFailed
        }
        if isEmpty {
            return .empty
        }
        if showsCopied {
            return .copied
        }
        if let note {
            return .note(note)
        }
        if let recap {
            return .recap(recap)
        }
        return standing(
            untidied: untidied,
            lostHedges: lostHedges,
            possiblyMissing: possiblyMissing
        )
    }

    /// 一直留著、等人處理的那幾種。跟上面拆開，SwiftLint 的複雜度才不會超過 10。
    private static func standing(
        untidied: Int,
        lostHedges: Int,
        possiblyMissing: [Int]
    ) -> Kind {
        if untidied > 0 {
            return .untidied(untidied)
        }
        if lostHedges > 0 {
            return .lostHedges(lostHedges)
        }
        return possiblyMissing.isEmpty ? .hidden : .possiblyMissing(possiblyMissing)
    }

    var body: some View {
        switch kind {
        case .hidden:
            EmptyView()
        case .polishing:
            StatusStrip(
                glyph: .working,
                message: "整理中…口語稿還在",
                actionTitle: "取消",
                action: onCancel
            )
        case .polishFailed:
            StatusStrip(
                glyph: .failed,
                message: "整理沒有成功，口語稿還在。",
                actionTitle: "再試一次",
                action: onRetry
            )
        case .saveFailed:
            StatusStrip(glyph: .failed, message: "改的字沒存進去，字還在這裡。再改一個字會再存一次。")
        case .titleSaveFailed:
            StatusStrip(glyph: .failed, message: "標題沒存進去，字還在這裡。再改一個字會再存一次。")
        case .empty:
            StatusStrip(glyph: .note, message: "沒有文字可以複製")
        case .copied:
            StatusStrip(glyph: .done, message: "已複製")
        case let .note(message):
            StatusStrip(glyph: .done, message: message)
        case let .recap(recap):
            recapStrip(recap)
        case let .untidied(count):
            StatusStrip(
                glyph: .note,
                message: Self.untidiedMessage(count),
                actionTitle: "整理這篇",
                action: onRetry
            )
        case let .lostHedges(count):
            StatusStrip(
                glyph: .note,
                message: Self.lostHedgesMessage(count),
                actionTitle: "看哪幾個",
                action: onOpenHedges
            )
        case let .possiblyMissing(segments):
            StatusStrip(glyph: .note, message: Self.possiblyMissingMessage(segments))
        }
    }

    /// 只停三秒，整條都按得到，不用瞄準右邊那幾個字。一個字都沒改就沒有東西好看，不給按。
    @ViewBuilder
    private func recapStrip(_ recap: PolishRecap) -> some View {
        if recap.isUnchanged {
            StatusStrip(glyph: .done, message: recap.text)
        } else {
            StatusStrip(
                glyph: .done,
                message: recap.text,
                actionTitle: "看改了什麼",
                action: onOpenRecap
            )
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpenRecap)
        }
    }

    static func untidiedMessage(_ count: Int) -> String {
        "後面約 \(PlusNumber.text(count)) 字先留口語稿。"
    }

    static func lostHedgesMessage(_ count: Int) -> String {
        "\(count) 個數字少了「大概」這類字。"
    }

    static func possiblyMissingMessage(_ segments: [Int]) -> String {
        let numbers = segments.map(String.init).joined(separator: "、")
        return "第 \(numbers) 段可能漏字，對一下口語稿。"
    }
}
