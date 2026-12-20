import SwiftUI

/// 三頁怎麼排、怎麼換（2026-12-21 米：「想改成左右滑換頁」）。錄音頁一直在；文字稿和設定要看到了才放上來，
/// 換走就收掉，所以每次打開都會重讀，跟以前一樣。按鈕和手指滑走的是同一套。
extension RootView {
    /// 手勢停用的時候：這頁裡面還有推進去的頁（往右滑要留給「回上一頁」）、正在錄或錄音面板開著、正在選取要合併的篇。
    func canTurn(_ step: Int) -> Bool {
        guard page.neighbor(step) != nil, rootPages.contains(page), pageWidth > 0 else {
            return false
        }
        switch page {
        case .home:
            let launcher = RecordingLauncher.shared
            let isRecordingBusy = isRecordingShown || recorder.isRecording
                || launcher.hasOpenPanel || launcher.request != nil
            return !isRecordingBusy
        case .transcripts:
            return !isSelectingTranscripts
        case .settings:
            return true
        }
    }

    func offset(of other: RootPage) -> CGFloat {
        // 減少動態：錄音頁不動，另外兩頁蓋上來。
        if other == .home, reduceMotion {
            return .zero
        }
        return CGFloat(other.rawValue - page.rawValue) * pageWidth + dragOffset
    }

    /// 減少動態時不滑，改淡入淡出。手指拖的那次照樣跟著手指。
    func sideTransition(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge)
    }

    func beginDrag(_ step: Int) {
        dragStep = step
        guard let target = page.neighbor(step), target != .home else {
            return
        }
        // 從旁邊露出來的那頁從頭開始，不帶上次要打開的篇。
        if !sidePages.contains(target) {
            openingTranscript = nil
            settingsPath = []
        }
        sidePages.insert(target)
    }

    func drag(to translation: CGFloat) {
        guard let dragStep else {
            return
        }
        // 記著手指的速度，放手之後接著同一個速度滑。
        var transaction = Transaction()
        transaction.tracksVelocity = true
        withTransaction(transaction) {
            dragOffset = RootPage.clamped(
                translation: translation,
                step: dragStep,
                width: pageWidth
            )
        }
    }

    func endDrag(translation: CGFloat, velocity: CGFloat) {
        guard let step = dragStep else {
            return
        }
        dragStep = nil
        let landed = page.landing(
            step: step,
            translation: RootPage.clamped(translation: translation, step: step, width: pageWidth),
            velocity: velocity,
            width: pageWidth
        )
        withAnimation(Token.Motion.sheetRise(reduceMotion)) {
            page = landed
            dragOffset = .zero
        } completion: {
            // 還沒滑完又開始下一次拖，就等那一次收。
            if dragStep == nil {
                dropHiddenPages()
            }
        }
    }

    /// 按鈕、通知、錄音面板換頁都走這裡。
    func show(_ target: RootPage) {
        dragStep = nil
        withAnimation(Token.Motion.sheetRise(reduceMotion)) {
            page = target
            dragOffset = .zero
            if target != .home {
                sidePages.insert(target)
            }
            dropHiddenPages()
        }
    }

    private func dropHiddenPages() {
        if page != .transcripts {
            isSelectingTranscripts = false
        }
        let hidden = sidePages.subtracting([page])
        guard !hidden.isEmpty else {
            return
        }
        rootPages.subtract(hidden)
        sidePages.subtract(hidden)
    }
}

extension View {
    /// 這頁最外層看得到時才准左右滑：推了別頁進去就會消失，退回來又出現。
    func tracksRootPage(_ page: RootPage, in shown: Binding<Set<RootPage>>) -> some View {
        onAppear { shown.wrappedValue.insert(page) }
            .onDisappear { shown.wrappedValue.remove(page) }
    }
}
