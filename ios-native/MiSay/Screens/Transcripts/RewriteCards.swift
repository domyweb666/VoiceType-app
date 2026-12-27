import SwiftUI

/// 一張改寫卡上的字。先算好存著（`DerivedPages`）：詳情頁每重畫一次都重數每份的字數太浪費。
struct RewriteCard: Identifiable, Hashable {
    let id: UUID
    let name: String
    /// 「12/18・1,050 字」；串文寫幾則。
    let details: String
    /// 讀屏唸的整句：「口播稿，12 月 18 日，1,050 字」。斜線會被唸成分數。
    let spoken: String

    init(_ transcript: Transcript, calendar: Calendar = .current) {
        let month = calendar.component(.month, from: transcript.createdAt)
        let day = calendar.component(.day, from: transcript.createdAt)
        let text = transcript.displayText
        let amount = RewriteKind.isThreads(stored: transcript.sourceKind)
            ? "\(ThreadsParts.split(text).count) 則"
            : "\(DictationStats.countCharacters(text).formatted()) 字"
        id = transcript.id
        name = Self.name(forStored: transcript.sourceKind ?? "")
        details = "\(month)/\(day)・\(amount)"
        spoken = "\(name)，\(month) 月 \(day) 日，\(amount)"
    }

    /// 卡片窄，兩個長的名字縮短；其他照選單上的名字。
    static func name(forStored kind: String) -> String {
        switch RewriteKind(rawValue: kind) {
        case .videoScript: "口播稿"
        case .threads: "Threads"
        default: RewriteKind.title(forStored: kind)
        }
    }
}

/// 動作列上面那排改寫卡（2026-12-20 米：「開工」，依 12/20 交接）：改寫好的以前要進「AI」的面板才看得到。
/// 這排固定佔著底下，所以只放兩行字，正文才夠高。
/// 2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」：跟動作列一起放在淡紫上，卡片補白底。
struct RewriteCards: View {
    let cards: [RewriteCard]
    /// 改寫中、拆篇中先不給開：離開詳情頁會停掉。
    let canOpen: Bool
    let onOpen: (UUID) -> Void
    let onAdd: () -> Void

    private let shape = RoundedRectangle(
        cornerRadius: Token.Shape.radiusField,
        style: .continuous
    )

    var body: some View {
        VStack(alignment: .leading, spacing: Token.Space.xs) {
            Text("從這篇改寫出來的")
                .font(Token.Fonts.footnote)
                .foregroundStyle(Token.Horizon.groundSecondary)
                .padding(.horizontal, Token.Space.screen)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Token.Space.s) {
                    ForEach(cards) { cardButton($0) }
                    addButton
                }
                // 撐成一樣高：「改寫成…」只有一行字，跟著旁邊兩行的卡。
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Token.Space.screen)
            }
        }
        .padding(.top, Token.Space.s)
    }

    private func cardButton(_ card: RewriteCard) -> some View {
        Button {
            onOpen(card.id)
        } label: {
            VStack(alignment: .leading, spacing: Token.Space.xs) {
                Text(card.name)
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                Text(card.details)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
            .lineLimit(1)
            .padding(.horizontal, Token.Space.m)
            .padding(.vertical, Token.Space.s)
            .frame(
                minWidth: Token.Growth.cardMinWidth,
                minHeight: Token.Shape.minTap,
                alignment: .leading
            )
            .background(Token.Colors.rowBackground, in: shape)
            .overlay {
                shape.strokeBorder(Token.Colors.separator, lineWidth: Token.Shape.hairline)
            }
            .contentShape(shape)
            // 字色寫死了，按不了時系統不會自己變淡。
            .opacity(canOpen ? 1 : Token.Motion.disabledOpacity)
        }
        .buttonStyle(.plain)
        .disabled(!canOpen)
        .accessibilityLabel(card.spoken)
    }

    private var addButton: some View {
        Button(action: onAdd) {
            Text("＋ 改寫成…")
                .font(Token.Fonts.callout)
                .foregroundStyle(Token.Colors.link)
                .lineLimit(1)
                .padding(.horizontal, Token.Space.m)
                .frame(
                    minWidth: Token.Growth.cardMinWidth,
                    minHeight: Token.Shape.minTap,
                    maxHeight: .infinity
                )
                .overlay {
                    shape.strokeBorder(
                        Token.Colors.textTertiary,
                        style: StrokeStyle(
                            lineWidth: Token.Shape.hairline,
                            dash: Token.Shape.reviewFrameDash
                        )
                    )
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("改寫成其他格式")
    }
}
