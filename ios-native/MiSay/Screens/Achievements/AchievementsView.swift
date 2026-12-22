import SwiftUI

/// 所有成就（2026-12-15 貼紙改版，照豆鍵）：大數字拿到幾張，下面四區（錄了幾段、講了多久、
/// 講了多少字、錄音的日子），每區兩欄貼紙格子，字放很大時改一欄。點一格打開單張詳情。
/// 從設定頁那張成就卡的「所有成就」進來，錄音頁跳出的解鎖提示點了也到這裡。
/// 內容是深紫一塊；導覽列照 App 的紙白，返回鈕才看得清楚。
struct AchievementsView: View {
    /// 一排幾格（字放很大時改一欄）
    private static let columns = 2

    @State private var board = AchievementBoard(items: [], seen: [])
    @State private var detail: AchievementProgress?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize = Token.Achievements.scoreSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Token.Space.xl) {
                score
                ForEach(MiSayAchievements.sections) { section in
                    sectionView(section)
                }
            }
            .padding(.horizontal, Token.Space.screen)
            .padding(.vertical, Token.Space.l)
        }
        .background {
            Token.Achievements.background
                .ignoresSafeArea()
        }
        .navigationTitle("成就")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Token.Colors.groupedBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .onAppear(perform: reload)
        .fullScreenCover(item: $detail, onDismiss: reload) { item in
            AchievementDetailView(item: item, isFresh: board.isFresh(item))
        }
    }

    private var score: some View {
        HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
            Text(verbatim: "\(board.unlockedCount)")
                .font(Token.Achievements.score(scoreSize))
                .foregroundStyle(Token.Achievements.cream)
            Text(verbatim: "／\(board.items.count) 張")
                .font(Token.Fonts.sectionTitle)
                .foregroundStyle(Token.Achievements.creamSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("拿到 \(board.unlockedCount) 張，共 \(board.items.count) 張")
    }

    private func sectionView(_ section: MiSayAchievements.Section) -> some View {
        let items = board.items(metric: section.metric)
        return VStack(alignment: .leading, spacing: Token.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
                Text(section.title)
                    .font(Token.Fonts.sectionTitle)
                    .foregroundStyle(Token.Achievements.cream)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Token.Space.s)
                Text(verbatim: "\(items.filter(\.isUnlocked).count)／\(items.count)")
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Achievements.creamSecondary)
            }
            if typeSize.isAccessibilitySize {
                VStack(spacing: Token.Space.m) {
                    ForEach(items) { item in
                        card(item)
                    }
                }
            } else {
                Grid(horizontalSpacing: Token.Space.m, verticalSpacing: Token.Space.m) {
                    let starts = Array(stride(from: 0, to: items.count, by: Self.columns))
                    ForEach(starts, id: \.self) { start in
                        GridRow {
                            ForEach(items[start ..< min(
                                start + Self.columns,
                                items.count
                            )]) { item in
                                card(item)
                            }
                        }
                    }
                }
            }
        }
    }

    private func card(_ item: AchievementProgress) -> some View {
        AchievementCard(item: item, isFresh: board.isFresh(item), size: .grid) {
            detail = item
        }
    }

    private func reload() {
        board = Self.loadBoard()
    }

    /// 讀文字稿算數字、記下這次新解鎖的、帶上看過的集合。讀不到文字稿就當 0，解鎖過的照樣顯示。
    static func loadBoard(ledger: AchievementLedger = AchievementLedger()) -> AchievementBoard {
        let transcripts = (try? TranscriptStore().loadAll().transcripts) ?? []
        let metrics = MiSayAchievements.metrics(from: transcripts)
        ledger.record(metrics, in: MiSayAchievements.all)
        return AchievementBoard(
            items: ledger.progress(metrics, in: MiSayAchievements.all),
            seen: ledger.seenIDs()
        )
    }
}
