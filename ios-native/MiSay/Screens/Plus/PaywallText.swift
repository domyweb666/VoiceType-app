import Foundation

/// 付費頁上跟錢有關的每一句：時間軸、鈕上面兩行、鈕。全部照 App Store 讀來的方案算，不寫死。
/// 文字照 `.uiux/14-付費頁/說明.md` 第二節。
struct PaywallText {
    struct Step: Equatable {
        let systemImage: String
        let title: String
        let detail: String
    }

    enum Terms: Equatable {
        case trial(PlusPeriod)
        case payNow
    }

    static let choosePlan = "先選月繳或年繳"

    let offers: [PlusOffer]
    let selectedPlan: PlusPlan?
    let now: Date
    var dates = PlusDates()

    var selectedOffer: PlusOffer? {
        offers.first { $0.plan == selectedPlan }
    }

    /// 還沒選、兩個方案又一個能試用一個不能時是 nil：講哪一種都有一半是錯的，選了才講。
    var terms: Terms? {
        let considered = selectedOffer.map { [$0] } ?? offers
        guard let first = considered.first,
              considered.allSatisfy({ $0.trial == first.trial })
        else {
            return nil
        }
        guard let trial = first.trial else {
            return .payNow
        }
        return .trial(trial)
    }

    /// 鈕上面第一行：哪天扣、扣多少。
    var chargeLine: String? {
        guard let terms else {
            return nil
        }
        let day = switch terms {
        case let .trial(period): dates.monthDay(dates.end(of: period, from: now))
        case .payNow: "今天"
        }
        guard let offer = selectedOffer else {
            let choices = offers.map { "\($0.plan.title) \($0.displayPrice)" }
            return "\(day)扣\(choices.joined(separator: " 或"))"
        }
        return "\(day)扣 \(offer.displayPrice)，之後\(offer.period.everyWord)自動續訂"
    }

    /// 鈕上面第二行：哪天以前取消。試用短到那天已經過了就不寫，不叫人在過去的日子取消。
    var cancelLine: String? {
        guard let terms else {
            return nil
        }
        switch terms {
        case let .trial(period):
            let lastDay = dates.lastCancelDay(before: dates.end(of: period, from: now))
            guard lastDay >= dates.calendar.startOfDay(for: now) else {
                return nil
            }
            return "\(dates.monthDay(lastDay))以前取消，就不扣款。"
        case .payNow:
            guard let offer = selectedOffer else {
                return "到期前兩天取消，就不扣下一期。"
            }
            let lastDay = dates.lastCancelDay(before: dates.end(of: offer.period, from: now))
            return "\(dates.day(lastDay, for: offer.plan))以前取消，就不扣下一期。"
        }
    }

    var buttonTitle: String {
        guard let offer = selectedOffer else {
            return Self.choosePlan
        }
        guard let trial = offer.trial else {
            return "訂閱\(offer.plan.title)"
        }
        return "開始 \(trial.text)試用"
    }

    /// 年繳那列名稱下面的「每月約 NT$249，省 36%」；省不到 1% 就整句不出現。
    func note(for offer: PlusOffer) -> String? {
        guard let perMonth = offer.perMonthText,
              let monthly = offers.first(where: { $0.plan == .monthly }),
              let percent = PlusPricing.savingPercent(monthly: monthly.price, yearly: offer.price)
        else {
            return nil
        }
        return "每月約 \(perMonth)，省 \(percent)%"
    }

    /// 換方案、日期變了之後，讀屏主動唸的那兩行。
    var spokenLines: String {
        [chargeLine, cancelLine].compactMap(\.self).joined(separator: "。")
    }

    func steps(rules: PlusRules) -> [Step] {
        guard let terms else {
            return []
        }
        switch terms {
        case let .trial(period): return trialSteps(period, rules: rules)
        case .payNow: return payNowSteps
        }
    }

    private func trialSteps(_ period: PlusPeriod, rules: PlusRules) -> [Step] {
        let end = dates.end(of: period, from: now)
        let points = PlusNumber.text(rules.trialPoints)
        let hours = PlusNumber.text(rules.trialHours)
        let renewal = selectedOffer.map { "\($0.period.everyWord)續訂" } ?? "自動續訂"
        var steps = [
            Step(
                systemImage: "checkmark.circle",
                title: "今天",
                detail: "\(period.text)免費試用，不扣款。\n送 \(points) 點，可整理 \(hours) 小時。"
            ),
        ]
        // 試用太短、提醒的時間已經過了，就不會有那則通知，也不能說會提醒。
        if let reminder = dates.reminderTime(before: end), reminder > now {
            steps.append(
                Step(
                    systemImage: "bell",
                    title: dates.monthDay(reminder),
                    detail: "芋音提醒你快到期了。"
                )
            )
        }
        steps.append(
            Step(
                systemImage: "creditcard",
                title: dates.monthDay(end),
                detail: "第一次扣款，\(renewal)。"
            )
        )
        return steps
    }

    private var payNowSteps: [Step] {
        [
            Step(systemImage: "creditcard", title: "今天", detail: "付款後直接開始用。"),
            Step(
                systemImage: "arrow.clockwise",
                title: renewalDayTitle,
                detail: "自動續訂，扣下一期。"
            ),
            Step(systemImage: "clock", title: "想停的時候", detail: "已經付的那一期可以用完。"),
        ]
    }

    private var renewalDayTitle: String {
        guard let period = selectedOffer?.period, period.value == 1 else {
            return "到期那天"
        }
        switch period.unit {
        case .day: return "到期那天"
        case .month: return "每月 \(dates.dayOfMonth(now))"
        case .year: return "每年 \(dates.monthDay(now))"
        }
    }
}
