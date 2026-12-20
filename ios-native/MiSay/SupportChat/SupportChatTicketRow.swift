import SwiftUI

/// 清單的一列：上面摘要和日期；下面「#2」加狀態（等多米回覆、1 則新回覆、點進去還能接著寫）。已處理的整列字變淡
struct SupportChatTicketRow: View {
    let ticket: SupportChatTicket
    let now: Date
    let style: SupportChatStyle

    private var mainColor: Color {
        ticket.isResolved ? style.textSecondary : style.textPrimary
    }

    private var dayLabel: String? {
        ticket.date.map { SupportChatDates.shortDayLabel(
            $0,
            now: now,
            calendar: SupportChatDates.calendar
        ) }
    }

    /// 沒有新回覆時第二行的字
    private var statusText: String {
        switch ticket.status {
        case SupportChatStatus.resolved: SupportChatText.resolvedHint
        case SupportChatStatus.answered: SupportChatText.answered
        default: SupportChatText.waitingReply
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SupportChatMetric.gapS) {
            HStack(alignment: .firstTextBaseline, spacing: SupportChatMetric.gapS) {
                Text(ticket.summary)
                    .font(style.bodyFont)
                    .foregroundStyle(mainColor)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let dayLabel {
                    Text(dayLabel)
                        .font(style.footnoteFont)
                        .foregroundStyle(style.textSecondary)
                }
            }
            HStack(spacing: SupportChatMetric.gapS) {
                Text(SupportChatText.ticketNumber(ticket.ticketNo))
                    .font(style.footnoteFont)
                    .foregroundStyle(style.textSecondary)
                if ticket.unread > 0 {
                    Text(SupportChatText.unreadBadge(ticket.unread))
                        .font(style.footnoteFont.weight(.semibold))
                        .foregroundStyle(style.onAccent)
                        .padding(.horizontal, SupportChatMetric.gapS)
                        .frame(minHeight: SupportChatMetric.pillHeight)
                        .background(style.accent, in: Capsule())
                } else {
                    Text(statusText)
                        .font(style.footnoteFont)
                        .foregroundStyle(style.textSecondary)
                }
            }
        }
        .padding(.horizontal, SupportChatMetric.gapL)
        .padding(.vertical, SupportChatMetric.gapM)
        .frame(maxWidth: .infinity, minHeight: SupportChatMetric.touch, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// 給語音朗讀：「#2，可以長按活動直接改時間嗎？，今天，1 則新回覆」
    private var spoken: String {
        let status = ticket.unread > 0 ? SupportChatText.unreadBadge(ticket.unread) : statusText
        return [SupportChatText.ticketNumber(ticket.ticketNo), ticket.summary, dayLabel, status]
            .compactMap { $0 }
            .joined(separator: "，")
    }
}
