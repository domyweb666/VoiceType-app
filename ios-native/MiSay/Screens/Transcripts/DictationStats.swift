import SwiftUI

/// 口述統計：口述字數、節省時間、口述速度、總口述時間（2026-11-08 米：像 Typeless 那張）。
/// 只放設定頁，弧線下面第一塊；首頁那一行 2026-11-24 拿掉。
/// 全部從已存的文字稿算，不另外記資料。
struct DictationStats: Equatable {
    /// 手機打字一分鐘幾個字。注音大約 20～40，取 40：寧可「節省時間」算少，不灌水。
    static let typingCharactersPerMinute: Double = 40

    /// 口語稿的字數（講了多少），空白換行不算。
    let spokenCharacters: Int
    /// 文字稿的字數（拿去用的那份），算「打字要打多久」用這個。自己打的新文稿不算：那些字本來就是打的，沒省到。
    /// 改寫來的也不算：同一段話會算兩次。
    let writtenCharacters: Int
    let spokenSeconds: Double

    init(transcripts: [Transcript]) {
        spokenCharacters = transcripts.reduce(0) { $0 + Self.countCharacters($1.rawText) }
        writtenCharacters = transcripts.filter { !$0.isWritten && !$0.isDerived }
            .reduce(0) { $0 + Self.countCharacters($1.displayText) }
        spokenSeconds = transcripts.reduce(0) { $0 + max($1.durationSeconds, 0) }
    }

    static func countCharacters(_ text: String) -> Int {
        text.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.count
    }

    /// 一分鐘講幾個字；錄不到一秒就不算，免得除出一個嚇人的數字。
    var charactersPerMinute: Int {
        guard spokenSeconds >= 1 else {
            return 0
        }
        return Int((Double(spokenCharacters) / (spokenSeconds / 60)).rounded())
    }

    /// 用打的要多久，減掉實際講的時間；講得比打得慢就是 0，不給負數。
    var savedSeconds: Double {
        let typingSeconds = Double(writtenCharacters) / Self.typingCharactersPerMinute * 60
        return max(typingSeconds - spokenSeconds, 0)
    }

    /// 「45 秒」「12 分鐘」「3 小時 5 分」：數字與單位分開，卡片上單位字比較小。
    static func duration(_ seconds: Double) -> (value: String, unit: String) {
        let total = Int(seconds.rounded())
        if total < 60 {
            return ("\(total)", "秒")
        }
        let minutes = total / 60
        if minutes < 60 {
            return ("\(minutes)", "分鐘")
        }
        let rest = minutes % 60
        return rest == 0 ? ("\(minutes / 60)", "小時") : ("\(minutes / 60) 小時 \(rest)", "分")
    }
}

/// 兩欄兩列：大數字＋小單位在上，說明在下。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：拿掉淡色卡片，數字直接放在淡紫上。
struct DictationStatsCard: View {
    let stats: DictationStats

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // 字放很大時半個螢幕寬放不下「13 小時 28 分」，改一欄。
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Token.Space.m) {
                    charactersCell
                    savedCell
                    speedCell
                    spokenCell
                }
            } else {
                Grid(
                    alignment: .leading,
                    horizontalSpacing: Token.Space.l,
                    verticalSpacing: Token.Space.m
                ) {
                    GridRow {
                        charactersCell
                        savedCell
                    }
                    GridRow {
                        speedCell
                        spokenCell
                    }
                }
            }
        }
        .padding(.horizontal, Token.Space.m)
    }

    private var charactersCell: some View {
        cell(stats.spokenCharacters.formatted(), unit: "字", label: "口述字數")
    }

    private var savedCell: some View {
        let saved = DictationStats.duration(stats.savedSeconds)
        return cell(saved.value, unit: saved.unit, label: "節省時間")
    }

    private var speedCell: some View {
        cell("\(stats.charactersPerMinute)", unit: "字／分", label: "平均口述速度")
    }

    private var spokenCell: some View {
        let spoken = DictationStats.duration(stats.spokenSeconds)
        return cell(spoken.value, unit: spoken.unit, label: "總口述時間")
    }

    private func cell(_ value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Token.Space.xs) {
                Text(value)
                    .font(Token.Fonts.statValue)
                Text(unit)
                    .font(Token.Fonts.rowTitle)
            }
            .foregroundStyle(Token.Colors.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Text(label)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Horizon.groundSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
