import Foundation

/// 走芋音伺服器時下一塊送哪些字，都是純判斷（2026-12-25）。切塊照 `PolishChunks`。
enum TidyPlan {
    /// 伺服器一塊最多收幾個字，空白也算。
    static let maxServerCharacters = 2500

    struct Pick: Equatable {
        let text: String
        /// 送完這塊之後剩下的塊。
        let rest: [String]
    }

    /// 做好的塊裡，跟 `text` 開頭還一模一樣的有幾塊。
    static func keptCount(of sources: [String], in text: String) -> Int {
        var rest = Substring(text)
        for (index, source) in sources.enumerated() {
            guard rest.hasPrefix(source) else {
                return index
            }
            rest = rest.dropFirst(source.count)
        }
        return sources.count
    }

    /// 做好的塊後面還有哪幾塊。`sources` 要先對過（`keptCount`）。
    static func rest(of text: String, after sources: [String]) -> [String] {
        let done = sources.reduce(0) { $0 + $1.count }
        let rest = String(text.dropFirst(done))
        return rest.isEmpty ? [] : PolishChunks.split(rest)
    }

    /// 做好的塊接剩下的。沒有做好的就是照 `PolishChunks` 切，跟以前一樣。
    static func chunks(of text: String, after done: [String]) -> [String] {
        done.isEmpty ? PolishChunks.split(text) : done + rest(of: text, after: done)
    }

    /// 上次送出去還沒收到的那塊還對得上就先送它：伺服器可能做完了，換別的切法會再扣一次。
    /// `minCharacters` 是免費版一次最少算幾個字：最後一塊比它短就併進前一塊，不知道就是 nil。
    static func next(
        in rest: [String],
        sending: TidyRequest?,
        minCharacters: Int?
    ) -> Pick? {
        guard let first = rest.first else {
            return nil
        }
        if let sending, !sending.text.isEmpty, let left = dropping(sending.text, from: rest) {
            return Pick(text: sending.text, rest: left)
        }
        let others = Array(rest.dropFirst())
        if let minCharacters, others.count == 1, let last = others.first {
            let characters = DictationStats.countCharacters(last)
            let joined = first + last
            let isShort = characters > 0 && characters < minCharacters
            if isShort, !Transcript.isBlank(first), joined.count <= maxServerCharacters {
                return Pick(text: joined, rest: [])
            }
        }
        return Pick(text: first, rest: others)
    }

    /// 從最前面拿掉這段字；開頭不是它就回 nil。
    static func dropping(_ piece: String, from rest: [String]) -> [String]? {
        var remaining = rest
        var left = Substring(piece)
        while !left.isEmpty {
            guard let first = remaining.first else {
                return nil
            }
            if left.hasPrefix(first) {
                left = left.dropFirst(first.count)
                remaining.removeFirst()
            } else if first.hasPrefix(left) {
                remaining[0] = String(first.dropFirst(left.count))
                left = ""
            } else {
                return nil
            }
        }
        return remaining
    }

    /// 免費字數剩這麼多時，前面切多少送得出去：切在句尾，一個句尾都沒有才硬切。
    /// 切不出東西、或整塊都放得下，回 nil。
    static func cut(_ piece: String, toCharacters limit: Int) -> String? {
        var counted = 0
        var fitting = piece.startIndex
        var sentenceEnd = piece.startIndex
        for index in piece.indices {
            let character = piece[index]
            counted += DictationStats.countCharacters(String(character))
            guard counted <= limit else {
                break
            }
            fitting = piece.index(after: index)
            if PolishChunks.sentenceEnds.contains(character) {
                sentenceEnd = fitting
            }
        }
        guard fitting < piece.endIndex else {
            return nil
        }
        let heads = [sentenceEnd, fitting].map { String(piece[..<$0]) }
        return heads.first { !Transcript.isBlank($0) }
    }
}
