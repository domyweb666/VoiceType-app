import Foundation

/// 每次整理的小結（2026-12-20 米：「開工」，依 12/20 交接）：「這次：刪了 8 個字、補了 12 個標點、改了 5 處」。
/// 說的是這一次，不是整篇完成。不寫「贅字」：比對分不出刪的是不是贅字。
struct PolishRecap: Equatable, Sendable {
    /// 純刪掉的字。
    let removedCharacters: Int
    /// 純加上的標點。
    let addedMarks: Int
    /// 改了幾處：刪跟加貼在一起的算一處；只加了字的也算一處，不然加了字卻說沒改。
    let changedPlaces: Int

    init(_ diff: PolishDiff) {
        var removed = 0
        var marks = 0
        var places = 0
        // 沒動的字把整篇隔成一處一處，一處裡面可能只刪、只加、又刪又加。
        for place in diff.runs.split(whereSeparator: { $0.kind == .same }) {
            let deleted = place.filter { $0.kind == .removed }.reduce(0) { $0 + $1.text.count }
            let added = place.filter { $0.kind == .added }.map(\.text).joined()
            if added.isEmpty {
                removed += deleted
            } else if deleted == 0, added.allSatisfy(\.isPunctuation) {
                marks += added.count
            } else {
                places += 1
            }
        }
        removedCharacters = removed
        addedMarks = marks
        changedPlaces = places
    }

    var isUnchanged: Bool {
        removedCharacters + addedMarks + changedPlaces < 1
    }

    /// 0 的那幾項不寫。
    var text: String {
        guard !isUnchanged else {
            return "這次 AI 一個字都沒改。"
        }
        var parts: [String] = []
        if removedCharacters > 0 {
            parts.append("刪了 \(removedCharacters.formatted()) 個字")
        }
        if addedMarks > 0 {
            parts.append("補了 \(addedMarks.formatted()) 個標點")
        }
        if changedPlaces > 0 {
            parts.append("改了 \(changedPlaces.formatted()) 處")
        }
        return "這次：" + parts.joined(separator: "、")
    }

    /// 整篇的口語稿要跟哪一份比：AI 剛整理好、還沒被人改過的。沒整理成功的沒有；
    /// 接著錄過的篇，口語稿跟文字稿的順序對不上，也不比。
    static func polishedText(of transcript: Transcript) -> String? {
        transcript.combinedAt == nil ? transcript.originalDraft : nil
    }

    /// 長稿要比幾萬個字，放到背景算；太長手機比不動，回 nil。
    static func compare(from old: String, to new: String) async -> PolishRecap? {
        guard !PolishDiff.isTooLong(raw: old, polished: new) else {
            return nil
        }
        return await Task.detached(priority: .userInitiated) {
            PolishRecap(PolishDiff(from: old, to: new))
        }.value
    }
}
