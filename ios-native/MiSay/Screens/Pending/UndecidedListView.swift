import SwiftUI

/// 還沒決定的錄音（2026-12-25 米選做法 A）：按了「先放著」的、匯入的、App 被殺撿回來的、更新前就在排隊的。
/// 放在這裡什麼都不送，也不會自己刪。待轉錄（留下了、還沒整理好）是另一張清單，不混在一起。
struct UndecidedListView: View {
    /// 丟掉或復原之後通知首頁重算數字。
    let onChange: () -> Void
    /// 已經記成留下，請首頁換成「整理中」。
    let onKept: (URL) -> Void

    @Environment(TranscriptionQueue.self) private var queue
    @State private var recordings: [PendingRecordings.Recording] = []
    @State private var texts: [String: String] = [:]
    @State private var loadFailed = false
    @State private var dropped: PendingRecordings.Recording?
    @State private var problem: String?
    @State private var player = RecordingPlayer()

    static let title = "還沒決定的錄音"
    static let note = "放在這裡的不會送給 AI，也不會自己刪掉。"

    /// 「今天 09:12」。日子照文字稿清單右上角的寫法（今天、週二、11/17），後面接時間。
    static func dayAndTime(
        _ date: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let group = TranscriptListView.groupTitle(for: date, now: now, calendar: calendar)
        let day = group == TranscriptListView.todayTitle
            ? group
            : TranscriptListView.rowDate(for: date, group: group, now: now, calendar: calendar)
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
        return "\(day) \(date.formatted(style.hour().minute()))"
    }

    /// 那一列的字：轉出來的第一句；還沒有字就講現在怎樣。
    static func rowText(
        _ text: String,
        state: TranscriptionQueue.PreviewState?
    ) -> String {
        let opening = PlainTextExport.opening(of: text)
        guard opening.isEmpty else {
            let end = opening.firstIndex { PolishChunks.sentenceEnds.contains($0) }
            return String(opening[..<(end ?? opening.endIndex)])
        }
        return switch state {
        case nil, .transcribing:
            "正在手機上轉成文字…"
        case .done:
            "沒有聽到講話"
        case .failed:
            "沒轉出字，可以按播放聽"
        case .waitsForKeep:
            "按「整理」才會轉成文字"
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Token.Space.m) {
                ForEach(recordings) { card($0) }
                if !recordings.isEmpty {
                    Text(Self.note)
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Colors.textSecondary)
                        .padding(.horizontal, Token.Space.l)
                }
            }
            .padding(.horizontal, Token.Space.screen)
            .padding(.vertical, Token.Space.m)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Token.Colors.groupedBackground)
        .overlay { emptyNote }
        .safeAreaInset(edge: .bottom) { strip }
        .navigationTitle(Self.title)
        .navigationBarTitleDisplayMode(.large)
        .task {
            reload()
            await previewAll()
        }
        .onChange(of: queue.previews) { _, _ in reloadTexts() }
        .onChange(of: player.failedURL) { _, failed in
            if failed != nil {
                problem = RecordingDecisionView.playFailed
            }
        }
        .onDisappear { player.stop() }
    }

    /// 一段一段先在手機上轉，不同時跑好幾段。離開這頁就不再接下一段。
    private func previewAll() async {
        for recording in recordings where !Task.isCancelled {
            queue.startPreview(recordingAt: recording.url)
            await queue.waitForPreview(ofRecordingNamed: recording.id)
        }
    }

    private func reload() {
        do {
            recordings = try PendingRecordings().shelves().undecided
            loadFailed = false
        } catch {
            recordings = []
            loadFailed = true
        }
        reloadTexts()
    }

    private func reloadTexts() {
        for recording in recordings {
            texts[recording.id] = PendingRecordings.transcribedText(ofRecordingAt: recording.url)
        }
    }

    private func keep(_ recording: PendingRecordings.Recording) {
        player.stop()
        do {
            try queue.keep(recordingAt: recording.url)
            // 馬上從這裡拿掉：畫面換走之前再按一次也按不到。
            recordings.removeAll { $0.id == recording.id }
            onKept(recording.url)
        } catch {
            problem = RecordingDecisionView.keepFailed
        }
    }

    private func drop(_ recording: PendingRecordings.Recording) {
        player.stop()
        do {
            try queue.drop(recordingAt: recording.url)
            dropped = recording
            problem = nil
        } catch {
            problem = RecordingDecisionView.dropFailed
        }
        reload()
        onChange()
    }

    private func undoDrop(_ recording: PendingRecordings.Recording) {
        do {
            try queue.restoreDropped(recordingAt: recording.url)
            problem = nil
        } catch {
            problem = RecordingSheetView.undoFailed
        }
        dropped = nil
        reload()
        onChange()
    }
}

private extension UndecidedListView {
    func card(_ recording: PendingRecordings.Recording) -> some View {
        let time = Self.dayAndTime(recording.recordedAt)
        let length = RecordingSheetView.formatSpoken(recording.durationSeconds)
        return VStack(alignment: .leading, spacing: Token.Space.m) {
            HStack(spacing: Token.Space.m) {
                RecordingPlayButton(
                    isPlaying: player.isPlaying(recording.url),
                    subject: "\(time) 那段"
                ) {
                    problem = nil
                    player.toggle(recording.url)
                }
                VStack(alignment: .leading, spacing: Token.Space.xs) {
                    Text("\(time) · \(length)")
                        .font(Token.Fonts.footnote)
                        .foregroundStyle(Token.Colors.textSecondary)
                    Text(Self.rowText(
                        texts[recording.id] ?? "",
                        state: queue.previews[recording.id]
                    ))
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.textPrimary)
                    .lineLimit(1)
                }
            }
            HStack(spacing: Token.Space.m) {
                Button("不要") { drop(recording) }
                    .buttonStyle(SurfaceButtonStyle(
                        ink: Token.Colors.danger,
                        fill: Token.Colors.sunkenBackground,
                        minHeight: Token.Shape.minTap
                    ))
                    .accessibilityLabel("不要 \(time) 那段")
                Button("整理") { keep(recording) }
                    .buttonStyle(SurfaceButtonStyle(
                        ink: Token.Colors.onAccent,
                        fill: Token.Colors.textPrimary,
                        minHeight: Token.Shape.minTap
                    ))
                    .accessibilityLabel("整理 \(time) 那段")
            }
        }
        .padding(Token.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Token.Colors.rowBackground,
            in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
        )
    }

    @ViewBuilder
    var emptyNote: some View {
        if recordings.isEmpty {
            Text(loadFailed ? "這張清單讀不到，錄音檔都還在。" : "沒有還沒決定的錄音")
                .font(Token.Fonts.secondary)
                .foregroundStyle(Token.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Token.Space.xl)
        }
    }

    @ViewBuilder
    var strip: some View {
        if let problem {
            StatusStrip(glyph: .failed, message: problem)
                .padding(.horizontal, Token.Space.screen)
                .padding(.bottom, Token.Space.s)
        } else if let dropped {
            StatusStrip(
                glyph: .done,
                message: RecordingSheetView.droppedText(seconds: dropped.durationSeconds),
                actionTitle: "復原",
                action: { undoDrop(dropped) },
                isFloating: true
            )
            .padding(.horizontal, Token.Space.screen)
            .padding(.bottom, Token.Space.s)
        }
    }
}
