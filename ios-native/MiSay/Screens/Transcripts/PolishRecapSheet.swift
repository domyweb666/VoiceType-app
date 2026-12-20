import SwiftUI

/// 小結說的是哪兩份字：比的就是這一次，點開看到的跟小結的數字對得起來。
/// 補錄只比補的那段：整篇的口語稿順序跟文字稿對不上，比了會標一堆假的。
struct PolishRecapPair: Identifiable {
    let id = UUID()
    let old: String
    let new: String

    /// 借「AI 改了什麼」那頁畫，只有字，沒有錄音可以聽。不會存檔。
    var transcript: Transcript {
        Transcript(durationSeconds: 0, rawText: old, draftText: new, originalDraft: new)
    }
}

/// 點小結開的那張頁：這一次 AI 刪了什麼、加了什麼。整篇的比對與錄音照舊在「⋯ → 錄音與原稿」。
struct PolishRecapSheet: View {
    let pair: PolishRecapPair

    @State private var comparison: SourceComparison?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SourceSheetText(
                transcript: pair.transcript,
                showsDiff: true,
                comparison: $comparison
            )
            .background(Token.Colors.rowBackground)
            .navigationTitle("這次 AI 改了什麼")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .tint(Token.Colors.link)
                }
            }
        }
        .presentationDetents([.large])
        .presentationCornerRadius(Token.Shape.radiusSheet)
    }
}

/// 首頁錄完的完成畫面：預覽卡下面一行小結。背景算，算好才出現；不震，整理好那一下已經震過。
struct PolishRecapBelow: ViewModifier {
    /// 不講的時候給 nil（接回原本那篇的，小結在稿子裡講）。
    let transcript: Transcript?
    @State private var recap: PolishRecap?

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: Token.Space.s) {
            content
            if let recap {
                Text(recap.text)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: transcript?.polishedAt) {
            guard let transcript, let polished = PolishRecap.polishedText(of: transcript) else {
                recap = nil
                return
            }
            recap = await PolishRecap.compare(from: transcript.rawText, to: polished)
        }
    }
}
