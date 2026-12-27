import SwiftUI

/// 方案下面的說明：點數怎麼算、六種稿、付款說明、改寫範例。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：
/// 說明直接放在淡紫上，次要字換深一點的；範例留在白卡。
struct PaywallDetails: View {
    let rules: PlusRules

    var body: some View {
        VStack(alignment: .leading, spacing: Token.Space.l) {
            Group {
                section("點數怎麼算", Self.pointsNote(rules))
                section("改寫的六種稿", Self.kindsNote)
                Text("款項由你的 Apple 帳號付，到期自動續訂。取消的地方在 iPhone「設定 → 你的姓名 → 訂閱項目」。")
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Horizon.groundSecondary)
            }
            .padding(.horizontal, Token.Space.s)
            example
        }
        .foregroundStyle(Token.Colors.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func pointsNote(_ rules: PlusRules) -> String {
        // 手機和伺服器各有一個上限，先碰到哪個就停在哪個，寫小的那個。
        let limit = min(RewriteKind.maxSourceCharacters, rules.maxRewriteChars)
        return "照字數扣，按之前會先寫要扣幾點，沒做成的不扣。"
            + "沒用完的不留到下一期。"
            + "訂閱結束，點數就不能用了。改寫一次最多 \(PlusNumber.text(limit)) 字。"
    }

    static var kindsNote: String {
        let kinds = RewriteKind.allCases.map(\.title).joined(separator: "、")
        return "\(kinds)。改好另外存一份，原本的稿子不動。"
    }

    private func section(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            Text(title)
                .font(Token.Fonts.secondary.bold())
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(Token.Fonts.secondary)
        }
    }

    private var example: some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            caption("範例：講的時候")
            Text(
                "呃寫長文為什麼這麼難，就是每次坐下來都想一次寫好，然後就卡住了。"
                    + "後來我先用講的，走路的時候講，講完再回頭改，快很多。"
            )
            .foregroundStyle(Token.Colors.textSecondary)
            caption("改寫成知識文章，節錄")
                .padding(.top, Token.Space.s)
            Text("先用講的，再回頭改")
                .font(Token.Fonts.rowTitle)
            Text("寫長文，我先用講的。走路的時候講，講完再回頭改，快很多。")
            Text("以前卡在哪")
                .font(Token.Fonts.rowTitle)
                .padding(.top, Token.Space.xs)
            Text("每次坐下來都想一次寫好，然後就卡住了。")
        }
        .font(Token.Fonts.secondary)
        .padding(Token.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Token.Colors.rowBackground,
            in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
        )
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Token.Fonts.footnote)
            .foregroundStyle(Token.Colors.textSecondary)
    }
}
