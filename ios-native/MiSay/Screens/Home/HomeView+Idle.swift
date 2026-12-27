import SwiftUI

/// 首頁待機（B1）：上半部頂上那行鈕與待轉錄膠囊、訂閱狀態條、灰的計時與聲波；托盤裡是錄音鈕。
extension HomeView {
    var idleContent: some View {
        RecordingTrayLayout {
            titleRow
            PlusHomeStrip { plusRequest = .status }
            VStack(alignment: .leading, spacing: Token.Space.s) {
                RecordingTimer(recorder: nil, isDimmed: true)
                Text("按下面的鈕開始，講多久都可以。")
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textSecondary)
            }
            RecordingWaveform(recorder: nil)
        } tray: {
            recordButton
            Text("按一下開始講")
                .font(Token.Fonts.footnote)
                .foregroundStyle(Token.Colors.textSecondary)
        }
    }

    /// 剛丟掉一段時這行換成復原條，不然是兩顆膠囊。沒有東西時也留著這行的高度，計時才不會上下跳。
    @ViewBuilder
    private var titleRow: some View {
        if let droppedRecording {
            StatusStrip(
                glyph: .note,
                message: RecordingSheetView.droppedText(seconds: droppedRecording.durationSeconds),
                actionTitle: "復原",
                action: { undoDrop(droppedRecording) },
                isFloating: true
            )
            .frame(minHeight: Token.Shape.primaryTap)
        } else if undoFailed {
            StatusStrip(glyph: .failed, message: RecordingSheetView.undoFailed)
        } else {
            // 字放大、兩顆排不下一行時改成上下排。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Token.Space.s) { capsules }
                VStack(alignment: .trailing, spacing: Token.Space.s) { capsules }
            }
            .frame(maxWidth: .infinity, minHeight: Token.Shape.primaryTap, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var capsules: some View {
        if pendingCount > 0 {
            capsule("待轉錄 \(pendingCount) 個", route: .pending)
        }
        if undecidedCount > 0 {
            capsule("還沒決定 \(undecidedCount) 段", route: .undecided)
        }
    }

    @ViewBuilder
    private var recordButton: some View {
        let button = Button {
            showRecording(.record)
        } label: {
            RecordButtonLabel()
        }
        .accessibilityLabel("開始錄音")

        // 減少動態時不縮放，用系統預設的按壓回饋（變淡）。
        if reduceMotion {
            button
        } else {
            button.buttonStyle(RecordButtonStyle())
        }
    }

    /// 淡底膠囊（03-線框首頁 D、B1）：0 個時不出現，點了推入那張清單。
    private func capsule(_ title: String, route target: HomeRoute) -> some View {
        Button {
            route = target
        } label: {
            AccentCapsule {
                Text(title)
                    .fontWeight(.semibold)
                Image(systemName: "chevron.right")
                    .font(Token.Fonts.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Token.Shape.minTap)
            .contentShape(Rectangle())
        }
        // 膠囊自己有底，不要系統那層灰色按鈕底（2026-11-02 米真機截圖）。
        .buttonStyle(.plain)
    }
}

/// 按下去縮一下（2-4 回饋）。只在沒開「減少動態」時用。
private struct RecordButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? Token.Motion.recordPressScale : 1)
            .animation(Token.Motion.recordPress(false), value: configuration.isPressed)
    }
}
