import SwiftUI

/// 成就頁（2026-12-10 米：「加入成就」）。從設定的「成就」列進來，錄音頁跳出的解鎖提示點了也到這裡。
/// 解鎖的在上面、圖示是紅底；還沒的在下面、灰的，附進度條和還差多少。
struct AchievementsView: View {
    @State private var items: [AchievementProgress] = []

    var body: some View {
        List {
            Section {
                ForEach(items) { item in
                    AchievementRow(item: item)
                }
            } header: {
                Text(Self.summary(items))
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
            .listRowBackground(Token.Colors.rowBackground)
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.horizontal, Token.Space.screen, for: .scrollContent)
        .background(Token.Colors.groupedBackground)
        .navigationTitle("成就")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
    }

    static func summary(_ items: [AchievementProgress]) -> String {
        "解鎖了 \(items.filter(\.isUnlocked).count)／\(items.count) 個"
    }

    /// 解鎖的排前面，兩邊各自照清單的順序。讀不到文字稿就當 0，解鎖過的照樣顯示。
    private func reload() {
        let transcripts = (try? TranscriptStore().loadAll().transcripts) ?? []
        let metrics = MiSayAchievements.metrics(from: transcripts)
        let ledger = AchievementLedger()
        ledger.record(metrics, in: MiSayAchievements.all)
        let progress = ledger.progress(metrics, in: MiSayAchievements.all)
        items = progress.filter(\.isUnlocked) + progress.filter { !$0.isUnlocked }
    }
}

private struct AchievementRow: View {
    let item: AchievementProgress

    var body: some View {
        HStack(spacing: Token.Space.m) {
            Image(systemName: item.achievement.systemImage)
                .font(Token.Fonts.icon)
                .foregroundStyle(item.isUnlocked ? Token.Colors.actionInk : Token.Colors
                    .textTertiary)
                .frame(width: Token.Shape.achievementBadge, height: Token.Shape.achievementBadge)
                .background(
                    item.isUnlocked ? Token.Colors.actionFill : Token.Colors.sunkenBackground,
                    in: Circle()
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                Text(item.achievement.title)
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(
                        item.isUnlocked ? Token.Colors.textPrimary : Token.Colors.textSecondary
                    )
                Text(item.achievement.detail)
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textSecondary)
                if let unlockedAt = item.unlockedAt {
                    Text("\(unlockedAt.formatted(date: .abbreviated, time: .omitted)) 解鎖")
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Colors.textTertiary)
                } else {
                    ProgressView(value: item.fraction)
                        .tint(Token.Colors.accent)
                    Text(Self.remaining(item))
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Colors.textTertiary)
                }
            }
        }
        .padding(.vertical, Token.Space.xs)
        .accessibilityElement(children: .combine)
    }

    static func remaining(_ item: AchievementProgress) -> String {
        "\(min(item.value, item.achievement.goal).formatted())／\(item.achievement.goal.formatted())"
    }
}
