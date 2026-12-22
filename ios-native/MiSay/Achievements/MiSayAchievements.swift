import Foundation

/// 芋音自己的成就清單與數字。引擎在 `Achievement.swift`，其他 App 只要換掉這個檔。
/// 數字全從已存的文字稿算（跟 `DictationStats` 一樣），不另外記資料。
/// 自己打的新文稿、改寫和拆出來的篇不算錄音：那些字不是講出來的。
enum MiSayAchievements {
    enum Metric {
        static let recordings = "recordings"
        static let spokenMinutes = "spokenMinutes"
        static let spokenCharacters = "spokenCharacters"
        static let recordedDays = "recordedDays"
    }

    /// 所有成就頁的一區：同一個數字的放一起（2026-12-15 貼紙改版）。
    struct Section: Identifiable, Equatable {
        let title: String
        let metric: String

        var id: String {
            metric
        }
    }

    static let all: [Achievement] = recordings + minutes + characters + days

    /// 四區的順序跟清單一樣。
    static let sections = [
        Section(title: "錄了幾段", metric: Metric.recordings),
        Section(title: "講了多久", metric: Metric.spokenMinutes),
        Section(title: "講了多少字", metric: Metric.spokenCharacters),
        Section(title: "錄音的日子", metric: Metric.recordedDays),
    ]

    static func metrics(
        from transcripts: [Transcript],
        calendar: Calendar = .current
    ) -> [String: Int] {
        let spoken = transcripts.filter { !$0.isWritten && !$0.isDerived }
        let seconds = spoken.reduce(0) { $0 + max($1.durationSeconds, 0) }
        let characters = spoken.reduce(0) { $0 + DictationStats.countCharacters($1.rawText) }
        return [
            Metric.recordings: spoken.count,
            Metric.spokenMinutes: Int(seconds / 60),
            Metric.spokenCharacters: characters,
            Metric.recordedDays: AchievementDays.count(
                of: spoken.flatMap(recordingDates),
                calendar: calendar
            ),
        ]
    }

    /// 這篇是哪幾天錄的：補錄會併進原篇，那天也是有錄音的日子。
    private static func recordingDates(of transcript: Transcript) -> [Date] {
        [transcript.createdAt] + (transcript.mergedRecordings ?? []).map(\.mergedAt)
    }

    private static let recordings = [
        item("first-recording", "第一聲", "錄好第一段", "mic", Metric.recordings, 1),
        item("recordings-10", "說上手了", "錄滿 10 段", "mic.fill", Metric.recordings, 10),
        item("recordings-50", "常駐錄音室", "錄滿 50 段", "music.mic", Metric.recordings, 50),
        item("recordings-100", "百段", "錄滿 100 段", "rosette", Metric.recordings, 100),
    ]

    private static let minutes = [
        item("minutes-10", "暖好嗓子", "累積講了 10 分鐘", "timer", Metric.spokenMinutes, 10),
        item("minutes-60", "一小時", "累積講了 1 小時", "clock", Metric.spokenMinutes, 60),
        item(
            "minutes-300",
            "五小時",
            "累積講了 5 小時",
            "clock.badge.checkmark",
            Metric.spokenMinutes,
            300
        ),
    ]

    private static let characters = [
        item(
            "characters-1k",
            "千字",
            "講出 1,000 字",
            "text.alignleft",
            Metric.spokenCharacters,
            1000
        ),
        item(
            "characters-10k",
            "萬字",
            "講出 1 萬字",
            "doc.text",
            Metric.spokenCharacters,
            10000
        ),
        item(
            "characters-100k",
            "一本書",
            "講出 10 萬字，差不多一本書",
            "book.closed",
            Metric.spokenCharacters,
            100_000
        ),
    ]

    /// 2026-12-19 米定案：從連續改成累積。id 留著 streak 開頭：已經拿到的記在這個 id 上，
    /// 貼紙圖也照它找，改了等於收回重來。
    private static let days = [
        item(
            "streak-3",
            "連三天",
            "有錄音的日子加起來 3 天",
            "flame",
            Metric.recordedDays,
            3
        ),
        item(
            "streak-7",
            "一整週",
            "有錄音的日子加起來 7 天",
            "flame.fill",
            Metric.recordedDays,
            7
        ),
        item(
            "streak-30",
            "一整個月",
            "有錄音的日子加起來 30 天",
            "calendar",
            Metric.recordedDays,
            30
        ),
    ]

    // swiftlint:disable:next function_parameter_count
    private static func item(
        _ id: String,
        _ title: String,
        _ detail: String,
        _ systemImage: String,
        _ metric: String,
        _ goal: Int
    ) -> Achievement {
        Achievement(
            id: id,
            title: title,
            detail: detail,
            systemImage: systemImage,
            metric: metric,
            goal: goal
        )
    }
}
