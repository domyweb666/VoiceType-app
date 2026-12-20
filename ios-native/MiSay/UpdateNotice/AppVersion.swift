import Foundation

/// 版本號，逐段比數字：1.10 比 1.9 新，1.2 等於 1.2.0。有一段不是數字就當作比不了（nil）。
struct AppVersion: Comparable {
    private static let separator: Character = "."

    /// 尾巴的 0 去掉才存，缺的段當 0 就不用另外處理。
    private let numbers: [Int]

    init?(_ text: String) {
        let parts = text.split(separator: Self.separator, omittingEmptySubsequences: false)
        var numbers: [Int] = []
        for part in parts {
            // Int("+1") 也轉得過，所以先擋掉不是數字的字。
            guard part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part) else {
                return nil
            }
            numbers.append(number)
        }
        while numbers.last == 0 {
            numbers.removeLast()
        }
        self.numbers = numbers
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        lhs.numbers.lexicographicallyPrecedes(rhs.numbers)
    }

    /// 最後一段加一，給「模擬有新版本」用。比不了的版本號照原樣回。
    static func next(after text: String) -> String {
        var parts = text.split(separator: separator).map(String.init)
        guard let last = parts.popLast(), let number = Int(last) else {
            return text
        }
        return (parts + [String(number + 1)]).joined(separator: String(separator))
    }
}
