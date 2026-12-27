import SwiftUI

/// 整理中（B3，2026-11-27）：大標「整理中…」，下面一張白卡，「轉成文字」一段畫一格，下面一行「潤飾」。
/// 只畫流水真的回報得到的：轉到第幾段、是不是在潤飾。
/// 一段裡面轉了幾成不知道，所以正在轉的那格整格畫半透明金棕，不畫假的百分比。
/// 2026-12-27 米：「用 E 地平線」：首頁上大標在天空、弧線當進度、圓裡寫現在在做哪一步（`horizonProcessing`）。
extension RecordingResultView {
    static let processingTitle = "整理中…"
    /// S2-8：原本「先放著」聽起來像放著就會好，其實鎖屏太久會停。照實講。
    static let processingNote = "收起來也會繼續整理；鎖屏太久會先停，回到芋音接著做。"

    private var progress: RecordingProgress {
        let name = recordingURL.lastPathComponent
        // 補錄接回還沒有文字稿的原篇之後，流水在整理的是原篇那一整篇。
        let isWholeDraft = returningTo.map {
            queue.activity == .polishing(recording: $0.uuidString)
        } ?? false
        let activity = Self.ownActivity(
            queue.activity,
            recording: name,
            transcriptID: isWholeDraft ? returningTo : polishingID
        )
        return RecordingProgress(
            cells: Self.transcriptionCells(
                for: activity,
                recording: name,
                knownTotal: segmentTotal
            ),
            segment: Self.segmentText(for: activity, recording: name),
            isPolishing: Self.isPolishing(activity, recording: name)
        )
    }

    func horizonProcessing(_ horizon: HorizonContext) -> some View {
        let current = progress
        let shown = shownProgress?.advanced(to: current) ?? current
        return HorizonLowLayout(horizon: horizon, scene: .working(progress: shown.share)) {
            // 上一份、下兩份空，大字跟待機的「按一下開始講」差不多高。
            Spacer(minLength: Token.Space.l)
            HorizonHeadline(title: Self.processingTitle, detail: Self.processingNote)
            gapLine
                .padding(.top, Token.Space.s)
            Spacer(minLength: .zero)
            Spacer(minLength: .zero)
        } ground: {
            VStack(spacing: Token.Space.s) {
                stepText(shown)
                Spacer(minLength: Token.Space.m)
                Button("收起來") { close() }
                    .buttonStyle(SurfaceButtonStyle())
                    .layoutPriority(1)
            }
            .padding(.bottom, Token.Space.l)
        }
        .onChange(of: current, initial: true) { _, newer in
            shownProgress = shownProgress?.advanced(to: newer) ?? newer
        }
    }

    /// 圓裡的字。讀屏跟半頁面板一樣，兩步各到哪都唸。
    private func stepText(_ progress: RecordingProgress) -> some View {
        VStack(spacing: Token.Space.xs) {
            Text(progress.stepTitle)
                .font(Token.Fonts.statValue)
                .foregroundStyle(Token.Horizon.line)
            if let detail = progress.stepDetail {
                Text(detail)
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(GroundSecondaryStyle())
            }
        }
        // 矮螢幕又把字放到最大時縮一點，鈕才不會被擠出去。
        .minimumScaleFactor(Token.Horizon.labelMinScale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Self.spoken("轉成文字", progress.transcriptionDetail) + "。"
                + Self.spoken("潤飾", progress.polishDetail)
        )
    }

    var processingHeader: some View {
        RecordingHeader(title: Self.processingTitle, font: titleFont) {
            Text(Self.processingNote)
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textSecondary)
            gapLine
        }
    }

    var progressCard: some View {
        let shown = progress
        return VStack(alignment: .leading, spacing: Token.Space.l) {
            progressRow(
                title: "轉成文字",
                detail: shown.transcriptionDetail,
                isDetailActive: !shown.isTranscribed,
                cells: shown.cells
            )
            Rectangle()
                .fill(Token.Colors.separator)
                .frame(height: Token.Shape.hairline)
                .accessibilityHidden(true)
            progressRow(
                title: "潤飾",
                detail: shown.polishDetail,
                isDetailActive: shown.isPolishing,
                cells: [shown.isPolishing ? .working : .waiting]
            )
        }
        .padding(Token.Space.screen)
        .background(
            Token.Colors.rowBackground,
            in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
        )
    }

    private static func spoken(_ title: String, _ detail: String?) -> String {
        detail.map { "\(title)，\($0)" } ?? title
    }

    /// 一行標題＋右邊狀態字，下面一排格子。讀屏唸「轉成文字，第 2／3 段」，格子不唸。
    private func progressRow(
        title: String,
        detail: String?,
        isDetailActive: Bool,
        cells: [ProgressCell]
    ) -> some View {
        VStack(alignment: .leading, spacing: Token.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: Token.Space.s) {
                Text(title)
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(Token.Colors.textPrimary)
                Spacer(minLength: Token.Space.s)
                if let detail {
                    Text(detail)
                        .font(Token.Fonts.secondary.weight(isDetailActive ? .semibold : .regular))
                        .foregroundStyle(
                            isDetailActive ? Token.Colors.link : Token.Colors.textSecondary
                        )
                }
            }
            HStack(spacing: Token.Space.xs) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    Capsule()
                        .fill(Self.color(for: cell))
                        .frame(height: Token.Shape.progressBarHeight)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(title, detail))
    }

    private static func color(for cell: ProgressCell) -> Color {
        switch cell {
        case .done:
            Token.Colors.accent
        case .working:
            Token.Colors.accent.opacity(Token.Halo.workingCellOpacity)
        case .waiting:
            Token.Colors.sunkenBackground
        }
    }
}
