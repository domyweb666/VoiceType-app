import SwiftUI

/// 首頁待機（2026-12-27 米：「用 E 地平線」）：天空放頂上那行膠囊、訂閱狀態條、置中大字；錄音鈕在淡紫的圓裡。
/// 灰的 00:00、平的聲波、鈕下面重複的那句都拿掉了。
extension HomeView {
    func idleContent(_ horizon: HorizonContext) -> some View {
        HorizonLowLayout(horizon: horizon, scene: .idle) {
            VStack(spacing: Token.Space.m) {
                titleRow
                PlusHomeStrip { plusRequest = .status }
                    .multilineTextAlignment(.leading)
            }
            .padding(.top, Token.Space.m)
            // 上一份、下兩份空：大字偏上，離細弧遠一點。
            Spacer(minLength: Token.Space.l)
            HorizonHeadline(
                title: "按一下開始講",
                detail: "講多久都可以，講完會整理成文字稿。"
            )
            Spacer(minLength: .zero)
            Spacer(minLength: .zero)
        } ground: {
            recordButton
        }
    }

    /// 剛丟掉一段時這行換成復原條，不然是兩顆膠囊。沒有東西時也留著這行的高度，大字才不會上下跳。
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
            .multilineTextAlignment(.leading)
            .frame(minHeight: Token.Shape.primaryTap)
        } else if undoFailed {
            StatusStrip(glyph: .failed, message: RecordingSheetView.undoFailed)
                .multilineTextAlignment(.leading)
        } else {
            // 字放大、兩顆排不下一行時改成上下排。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Token.Space.s) { capsules }
                VStack(spacing: Token.Space.s) { capsules }
            }
            .frame(maxWidth: .infinity, minHeight: Token.Shape.primaryTap)
        }
    }

    @ViewBuilder
    private var capsules: some View {
        if undecidedCount > 0 {
            capsule("還沒決定 \(undecidedCount) 段", route: .undecided)
        }
        if pendingCount > 0 {
            capsule("待轉錄 \(pendingCount) 個", route: .pending)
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

    /// 白底細框的膠囊（2026-12-27 地平線的設計稿）：0 個時不出現，點了推入那張清單。
    private func capsule(_ title: String, route target: HomeRoute) -> some View {
        Button {
            route = target
        } label: {
            AccentCapsule(fill: Token.Colors.rowBackground, ink: Token.Colors.link) {
                Text(title)
                    .fontWeight(.semibold)
                Image(systemName: "chevron.right")
                    .font(Token.Fonts.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .overlay {
                Capsule()
                    .strokeBorder(Token.Colors.separator, lineWidth: Token.Shape.hairline)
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
