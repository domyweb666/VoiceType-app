import SwiftUI

/// 錄音頁頂上跳出的「解鎖成就」提示。整理好一篇、回到前景時重算一次；有新解鎖就從上面滑下來，
/// 停幾秒自己收，點了到成就頁。第一次算（新裝、更新上來）就算一口氣解鎖很多個，也只講一句總數。
/// 2026-12-15 貼紙改版：左邊的獎章圖示換成拿到的那張貼紙（好幾張一起拿到放第一張）。
struct AchievementToast: ViewModifier {
    let onOpen: () -> Void

    @Environment(TranscriptionQueue.self) private var queue
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var message: String?
    @State private var stickerName: String?
    @State private var shownCount = 0
    @State private var hideTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let message {
                    banner(message)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(
                reduceMotion ? nil : .easeInOut(duration: Token.Motion.modeSwitch),
                value: message
            )
            .sensoryFeedbackIfEnabled(Token.Haptics.transcriptReady, trigger: shownCount)
            .task { check() }
            .onChange(of: queue.activity) { _, activity in
                if activity == .idle {
                    check()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    check()
                }
            }
    }

    static func message(for fresh: [Achievement]) -> String? {
        guard let first = fresh.first else {
            return nil
        }
        return fresh.count == 1 ? "解鎖成就：\(first.title)" : "解鎖了 \(fresh.count) 個成就"
    }

    private func banner(_ text: String) -> some View {
        Button {
            dismiss()
            onOpen()
        } label: {
            HStack(spacing: Token.Space.s) {
                if let stickerName {
                    Image(stickerName)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Token.Achievements.toastSticker,
                            height: Token.Achievements.toastSticker
                        )
                        .accessibilityHidden(true)
                }
                Text(text)
                    .font(Token.Fonts.rowTitle)
                    .foregroundStyle(Token.Colors.actionInk)
            }
            .padding(.leading, Token.Space.xs)
            .padding(.trailing, Token.Space.l)
            .padding(.vertical, Token.Space.xs)
            .frame(minHeight: Token.Shape.minTap)
            .background(Token.Colors.actionFill, in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, Token.Space.s)
        .accessibilityHint("點兩下看全部成就")
    }

    private func check() {
        let transcripts = (try? TranscriptStore().loadAll().transcripts) ?? []
        let fresh = AchievementLedger().record(
            MiSayAchievements.metrics(from: transcripts),
            in: MiSayAchievements.all
        )
        guard let text = Self.message(for: fresh) else {
            return
        }
        message = text
        stickerName = fresh.first?.imageName
        shownCount += 1
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(Token.Motion.toastSeconds))
            guard !Task.isCancelled else {
                return
            }
            message = nil
        }
    }

    private func dismiss() {
        hideTask?.cancel()
        message = nil
    }
}

extension View {
    func achievementToast(onOpen: @escaping () -> Void) -> some View {
        modifier(AchievementToast(onOpen: onOpen))
    }
}
