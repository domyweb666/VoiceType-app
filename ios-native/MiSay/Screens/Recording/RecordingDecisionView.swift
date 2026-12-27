import SwiftUI

/// 錄完先停在這裡問「這段要留嗎？」（2026-12-25 米選做法 A）。按「留下」之前什麼都不送出手機。
/// 可以重播、看手機先轉出來的字；字還在轉、轉不出來，三顆鈕都照樣能按。
/// 首頁原地版與編輯頁的半頁版同一套，差別在大標的字級與要不要墊白卡。
struct RecordingDecisionView: View {
    let queue: TranscriptionQueue
    let recordingURL: URL
    let captureGaps: CaptureWatch.Gaps
    let isInline: Bool
    let onKept: () -> Void
    let onSetAside: (RecordingSheetView.SetAside) -> Void

    @State private var player = RecordingPlayer()
    @State private var peaks: [Double] = []
    @State private var text = ""
    @State private var problem: String?
    /// 2026-12-27 米：「用 E 地平線」：首頁上標題在天空，播放列和字直接放在淡紫裡，不墊白卡。
    @Environment(\.horizon) private var horizon
    /// 按過其中一顆就不再收第二下。
    @State private var hasChosen = false

    static let title = "這段要留嗎？"
    static let keepFailed = "沒記下來，錄音還在，也沒有送出去。再按一次。"
    static let dropFailed = "沒丟成，錄音還在。再按一次。"
    static let playFailed = "這段放不出來，錄音檔還在。"
    static let peakCount = 28

    static func subtitle(seconds: Double) -> String {
        "錄了 \(RecordingSheetView.formatSpoken(seconds))，還沒送給 AI。"
    }

    /// 字的那張卡上，除了字還要講什麼；轉好了回 nil。
    static func textNote(
        for state: TranscriptionQueue.PreviewState?,
        hasText: Bool
    ) -> String? {
        switch state {
        case nil, .transcribing:
            hasText ? "後面的還在轉…" : "正在手機上轉成文字…"
        case .done:
            hasText ? nil : "這段沒有聽到講話。"
        case .failed:
            hasText ? "後面的沒轉出來，可以按播放聽。" : "手機沒轉出這段的字，可以按播放聽。"
        case .waitsForKeep:
            hasText ? nil : "你選的是 OpenAI 轉錄，按「留下」之後才會送出去轉成文字。"
        }
    }

    var body: some View {
        RecordingTrayLayout {
            header
        } ground: {
            playerCard
            textCard
            if let problem {
                StatusStrip(glyph: .failed, message: problem)
            }
        } tray: {
            Button("留下，開始整理", action: keep)
                .buttonStyle(PrimaryButtonStyle())
            HStack(spacing: Token.Space.m) {
                Button("不要這段", action: drop)
                    .buttonStyle(SurfaceButtonStyle(ink: Token.Colors.danger))
                Button("先放著") { setAside(.later) }
                    .buttonStyle(SurfaceButtonStyle())
            }
        }
        .disabled(hasChosen)
        .task {
            queue.startPreview(recordingAt: recordingURL)
            reloadText()
            peaks = await Self.loadPeaks(of: recordingURL)
        }
        .onChange(of: previewState) { _, _ in reloadText() }
        .onDisappear { player.stop() }
    }

    private var recording: PendingRecordings.Recording {
        PendingRecordings.recording(at: recordingURL)
    }

    private var previewState: TranscriptionQueue.PreviewState? {
        queue.previews[recordingURL.lastPathComponent]
    }

    private static func loadPeaks(of url: URL) async -> [Double] {
        let count = peakCount
        return await Task.detached(priority: .userInitiated) {
            RecordingPeaks.load(from: url, count: count)
        }.value
    }

    private func reloadText() {
        text = PendingRecordings.transcribedText(ofRecordingAt: recordingURL)
    }

    private func keep() {
        guard !hasChosen else {
            return
        }
        player.stop()
        do {
            try queue.keep(recordingAt: recordingURL)
            hasChosen = true
            onKept()
        } catch {
            problem = Self.keepFailed
        }
    }

    private func drop() {
        guard !hasChosen else {
            return
        }
        player.stop()
        do {
            try queue.drop(recordingAt: recordingURL)
            setAside(.dropped)
        } catch {
            problem = Self.dropFailed
        }
    }

    private func setAside(_ kind: RecordingSheetView.SetAsideKind) {
        guard !hasChosen else {
            return
        }
        hasChosen = true
        player.stop()
        onSetAside(RecordingSheetView.SetAside(kind: kind, recording: recording))
    }
}

private extension RecordingDecisionView {
    var header: some View {
        RecordingHeader(
            title: Self.title,
            font: isInline ? Token.Fonts.largeTitle : Token.Fonts.sectionTitle
        ) {
            Text(Self.subtitle(seconds: recording.durationSeconds))
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textSecondary)
            if let gapText = RecordingSheetView.gapText(for: captureGaps) {
                Text(gapText)
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
        }
    }

    var playerCard: some View {
        HStack(spacing: Token.Space.m) {
            RecordingPlayButton(
                isPlaying: player.isPlaying(recordingURL),
                subject: "這段錄音",
                isProminent: true
            ) {
                problem = player.toggle(recordingURL) ? nil : Self.playFailed
            }
            bars
            Text(RecordingSheetView.formatElapsed(recording.durationSeconds))
                .font(Token.Fonts.secondary)
                .monospacedDigit()
                .foregroundStyle(GroundSecondaryStyle())
        }
        .modifier(DecisionCard())
    }

    /// 這段錄音的聲音大小，播到的那幾根變深。裝飾，讀屏不唸。
    var bars: some View {
        HStack(spacing: Token.Space.xs) {
            ForEach(Array(peaks.enumerated()), id: \.offset) { index, peak in
                let isPlayed = Double(index) < player.progress * Double(peaks.count)
                Capsule()
                    .fill(isPlayed ? playedColor : unplayedColor)
                    .frame(height: max(Token.Space.xs, Token.Shape.minTap * peak))
            }
        }
        .frame(maxWidth: .infinity, minHeight: Token.Shape.minTap)
        .accessibilityHidden(true)
    }

    private var playedColor: Color {
        horizon == nil ? Token.Colors.textPrimary : Token.Horizon.line
    }

    private var unplayedColor: Color {
        horizon == nil ? Token.Colors.textTertiary : Token.Horizon.track
    }

    var textCard: some View {
        VStack(alignment: .leading, spacing: Token.Space.s) {
            Text("你剛剛講的")
                .font(Token.Fonts.footnote)
                .foregroundStyle(GroundSecondaryStyle())
            if !text.isEmpty {
                Text(text)
                    .font(Token.Fonts.body)
                    .lineSpacing(Token.Space.lineSpacing)
                    .foregroundStyle(Token.Colors.textPrimary)
            }
            if let note = Self.textNote(for: previewState, hasText: !text.isEmpty) {
                Text(note)
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(GroundSecondaryStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(DecisionCard())
    }
}

/// 白卡（跟整理中、完成的預覽卡同一套）。首頁上不墊，直接放在淡紫裡。
private struct DecisionCard: ViewModifier {
    @Environment(\.horizon) private var horizon

    func body(content: Content) -> some View {
        content
            .padding(horizon == nil ? Token.Space.l : .zero)
            .background(
                horizon == nil ? Token.Colors.rowBackground : .clear,
                in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
            )
    }
}
