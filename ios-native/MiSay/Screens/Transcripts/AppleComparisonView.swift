import SwiftUI

/// 「錄音與原稿」→「跟 Apple 本機比」（2026-12-09 米：「兩個並存，先比」）：同一段留存的錄音用 Apple 本機再轉一次，
/// 跟這篇的口語稿對著看。只在這一頁看，不存、不動這一篇；離開就丟，再進來重轉（不花錢，只花時間）。
struct AppleComparisonView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case diff = "差在哪"
        case apple = "Apple 轉的"

        var id: Self {
            self
        }
    }

    enum Phase {
        case working
        case finished(text: String, seconds: Int, diff: PolishDiff?)
        case failed(String)
    }

    let transcript: Transcript
    let queue: TranscriptionQueue
    @State private var phase = Phase.working
    @State private var mode = Mode.diff

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Token.Space.l) {
                content
            }
            .padding(Token.Space.l)
        }
        .safeAreaInset(edge: .top) { modePicker }
        .background(Token.Colors.rowBackground)
        .navigationTitle("跟 Apple 本機比")
        .navigationBarTitleDisplayMode(.inline)
        .task { await run() }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .working:
            ProgressView(progressText)
                .frame(maxWidth: .infinity)
        case let .failed(message):
            note(message)
        case let .finished(text, seconds, diff):
            note(Self.summary(appleText: text, seconds: seconds, rawText: transcript.rawText))
            if mode == .apple {
                bodyText(Text(text))
            } else if let diff {
                note("劃掉的是口語稿的字，畫底線的是 Apple 的字。")
                bodyText(Text(SourceSheetText.attributed(diff)))
            } else {
                note("這篇太長，手機比不動。切到「Apple 轉的」自己對照。")
            }
        }
    }

    @ViewBuilder
    private var modePicker: some View {
        if case .finished = phase {
            Picker("顯示", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Token.Space.l)
            .padding(.vertical, Token.Space.s)
            .background(Token.Colors.rowBackground)
        }
    }

    /// 流水在轉這一篇時會報第幾段；只有一段、或還在解壓錄音時沒有段數可講。
    private var progressText: String {
        RecordingResultView.segmentText(
            for: queue.activity,
            recording: transcript.id.uuidString
        ) ?? "轉錄中"
    }

    static func summary(appleText: String, seconds: Int, rawText: String) -> String {
        "Apple 本機 \(appleText.count) 字，花了 \(seconds) 秒。口語稿 \(rawText.count) 字。"
    }

    private func run() async {
        let startedAt = Date()
        do {
            guard let text = try await queue.transcribeWithApple(transcript) else {
                phase = .failed("這篇正在整理，等它好了再比。")
                return
            }
            let seconds = Int(Date().timeIntervalSince(startedAt))
            let diff = await Self.diff(from: transcript.rawText, to: text)
            phase = .finished(text: text, seconds: seconds, diff: diff)
        } catch is CancellationError {
            // 自己離開這一頁，不跳訊息。
            return
        } catch let failure as AppleTranscriber.Failure {
            phase = .failed(RecordingResultView.reason(for: failure))
        } catch {
            phase = .failed("這篇的錄音讀不出來。")
        }
    }

    /// 一小時的稿子要比幾萬個字，放到背景算；太長就不比（跟「AI 改了什麼」同一個上限）。
    private static func diff(from rawText: String, to appleText: String) async -> PolishDiff? {
        guard !PolishDiff.isTooLong(raw: rawText, polished: appleText) else {
            return nil
        }
        return await Task.detached(priority: .userInitiated) {
            PolishDiff(from: rawText, to: appleText)
        }.value
    }

    private func bodyText(_ text: Text) -> some View {
        text
            .font(Token.Fonts.body)
            .foregroundStyle(Token.Colors.textPrimary)
            .lineSpacing(Token.Space.lineSpacing)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .font(Token.Fonts.footnote)
            .foregroundStyle(Token.Colors.textSecondary)
    }
}
