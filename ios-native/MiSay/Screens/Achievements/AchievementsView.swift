import SwiftUI

/// 所有成就（2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」）：弧線上面大數字拿到幾張，
/// 弧線本身就是進度；下面四區（錄了幾段、講了多久、講了多少字、錄音的日子），貼紙直接放在淡紫上，
/// 一排四格，字放很大時改一欄。點一格打開單張詳情。
/// 從設定頁的「拿到 8／13 張」進來，錄音頁跳出的解鎖提示點了也到這裡。
struct AchievementsView: View {
    /// 一排幾格（字放很大時改一欄）
    private static let columns = 4

    @State private var board = AchievementBoard(items: [], seen: [])
    @State private var detail: AchievementProgress?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize = Token.Horizon.pageNumberSize

    var body: some View {
        ScrollView {
            VStack(spacing: Token.Space.m) {
                HorizonSky { score }
                VStack(alignment: .leading, spacing: Token.Space.xl) {
                    ForEach(MiSayAchievements.sections) { section in
                        sectionView(section)
                    }
                }
                .padding(.horizontal, Token.Space.screen)
                .padding(.bottom, Token.Space.l)
            }
        }
        .horizonPage(progress: board.fraction)
        .navigationTitle("成就")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .fullScreenCover(item: $detail, onDismiss: reload) { item in
            AchievementDetailView(item: item, isFresh: board.isFresh(item))
        }
    }

    private var score: some View {
        HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
            Text(verbatim: "\(board.unlockedCount)")
                .font(Token.Horizon.headline(scoreSize))
                .foregroundStyle(Token.Colors.textPrimary)
            Text(verbatim: "／\(board.items.count) 張")
                .font(Token.Fonts.statValue)
                .foregroundStyle(Token.Colors.textSecondary)
        }
        // 字很大時數字不能換行，放不下就縮。
        .lineLimit(1)
        .minimumScaleFactor(Token.Horizon.labelMinScale)
        .padding(.horizontal, Token.Space.screen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("拿到 \(board.unlockedCount) 張，共 \(board.items.count) 張")
    }

    private func sectionView(_ section: MiSayAchievements.Section) -> some View {
        let items = board.items(metric: section.metric)
        return VStack(alignment: .leading, spacing: Token.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
                Text(section.title)
                    .font(Token.Fonts.sectionTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Token.Space.s)
                Text(verbatim: "\(items.filter(\.isUnlocked).count)／\(items.count)")
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Horizon.groundSecondary)
            }
            LazyVGrid(columns: gridColumns, spacing: Token.Space.l) {
                ForEach(items) { item in
                    AchievementCard(item: item, isFresh: board.isFresh(item), place: .grid) {
                        detail = item
                    }
                }
            }
        }
    }

    private var gridColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: Token.Space.xs, alignment: .top),
            count: typeSize.isAccessibilitySize ? 1 : Self.columns
        )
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
