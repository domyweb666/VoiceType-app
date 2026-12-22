import SwiftUI

/// 「⋯ → 這篇一路長大」（2026-12-20 米：「開工」，依 12/20 交接）：一條字數的折線，底下幾列這篇做過的事。
/// 只講做過的：沒有目標、沒有比例、沒有「寫完了」。0 的列不寫。
struct GrowthSheet: View {
    struct Row: Equatable, Identifiable {
        let title: String
        let value: String

        var id: String {
            title
        }
    }

    let transcript: Transcript

    @Environment(\.dismiss) private var dismiss
    /// 還在算、太長不算、沒有 AI 那份可以比，都是 nil。
    @State private var changedPlaces: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                card.padding(Token.Space.screen)
            }
            .background(Token.Colors.groupedBackground)
            .navigationTitle("這篇一路長大")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .tint(Token.Colors.link)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
        .task { await countChangedPlaces() }
    }

    static func rows(for transcript: Transcript, changedPlaces: Int?) -> [Row] {
        let rows = [
            row("錄了", transcript.recordingCount, unit: "段"),
            row("中途補錄", transcript.addedRecordingCount, unit: "次"),
            row("整理過", transcript.polishCount, unit: "次"),
            row("自己改了", changedPlaces ?? 0, unit: "處"),
        ]
        return rows.compactMap { $0 }
    }

    private static func row(_ title: String, _ amount: Int, unit: String) -> Row? {
        amount > 0 ? Row(title: title, value: "\(amount.formatted()) \(unit)") : nil
    }

    private static func length(_ characters: Int) -> String {
        "\(characters.formatted()) 字"
    }

    private var card: some View {
        let counts = transcript.growthPoints.map(\.characters)
        return VStack(alignment: .leading, spacing: Token.Space.l) {
            if let first = counts.first, let last = counts.last {
                if counts.count > 1 {
                    growth(counts, from: first, to: last)
                } else {
                    rowView(Row(title: "現在", value: Self.length(last)))
                }
            }
            ForEach(Self.rows(for: transcript, changedPlaces: changedPlaces)) { rowView($0) }
        }
        .padding(Token.Space.screen)
        .background(
            Token.Colors.rowBackground,
            in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
        )
    }

    private func growth(_ counts: [Int], from first: Int, to last: Int) -> some View {
        VStack(spacing: Token.Space.s) {
            chart(counts)
            HStack(alignment: .firstTextBaseline) {
                Text(Self.length(first))
                Spacer()
                Text(Self.length(last))
            }
            .font(Token.Fonts.footnote)
            .foregroundStyle(Token.Colors.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("從 \(Self.length(first))寫到 \(Self.length(last))")
    }

    private func chart(_ counts: [Int]) -> some View {
        GeometryReader { proxy in
            let points = GrowthLine.points(for: counts, in: proxy.size)
            Path { $0.addLines(points) }
                .stroke(
                    Token.Colors.link,
                    style: StrokeStyle(
                        lineWidth: Token.Growth.lineWidth,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            if let end = points.last {
                Circle()
                    .fill(Token.Achievements.gold)
                    .overlay {
                        Circle()
                            .strokeBorder(Token.Colors.link, lineWidth: Token.Growth.endDotLine)
                    }
                    .frame(width: Token.Growth.endDot, height: Token.Growth.endDot)
                    .position(end)
            }
        }
        .frame(height: Token.Growth.chartHeight)
        // 線尾那顆點有一半在線外，留出來才不會畫到卡片的內距裡。
        .padding(Token.Growth.endDot / 2)
    }

    private func rowView(_ row: Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Token.Space.m) {
            Text(row.title)
                .font(Token.Fonts.body)
            Spacer(minLength: Token.Space.s)
            Text(row.value)
                .font(Token.Fonts.rowTitle)
                .multilineTextAlignment(.trailing)
        }
        .foregroundStyle(Token.Colors.textPrimary)
        .accessibilityElement(children: .combine)
    }

    /// 比的是 AI 剛整理好的那份跟現在的字。長稿要比好幾萬字，放背景，算好那列才出現。
    private func countChangedPlaces() async {
        guard let original = transcript.originalDraft, let current = transcript.draftText,
              !PolishDiff.isTooLong(raw: original, polished: current)
        else {
            return
        }
        changedPlaces = await Task.detached(priority: .userInitiated) {
            PolishDiff(from: original, to: current).changedPlaceCount
        }.value
    }
}

/// 折線每一點畫在哪。
enum GrowthLine {
    /// 高度從 0 算起：只放大最高最低那一截的話，整理少了 20 個字看起來會像掉了一半。
    /// 一點隔一樣寬，不照時間：隔一星期才改的稿，照時間畫會擠成一團。
    static func points(for counts: [Int], in size: CGSize) -> [CGPoint] {
        guard counts.count > 1, let highest = counts.max(), highest > 0 else {
            return []
        }
        let step = size.width / CGFloat(counts.count - 1)
        return counts.enumerated().map { index, count in
            let share = CGFloat(count) / CGFloat(highest)
            return CGPoint(x: CGFloat(index) * step, y: size.height * (1 - share))
        }
    }
}

extension PolishDiff {
    /// 改了幾處：連在一起的刪與加算一處。中間只隔空白換行的也算同一處，不然一次貼三段會變三處。
    var changedPlaceCount: Int {
        var count = 0
        var isInsidePlace = false
        for run in runs {
            if run.kind != .same {
                count += isInsidePlace ? 0 : 1
                isInsidePlace = true
            } else if !Transcript.isBlank(run.text) {
                isInsidePlace = false
            }
        }
        return count
    }
}
