import SwiftUI

/// 「⋯ → 其他 → 用「改得好讀」再整理一次」（2026-12-09 米：「一開始是選保留原聲，文本效果我覺得不好，
/// 可以按讓他再優化一次（選強效果的）」）。只有當初用保留原聲整理的篇才有；送出去的是現在的文字稿，
/// 換掉之前留一版（`TranscriptionQueue+Repolish`）。會再花一次 Claude 的錢，所以先問一次。
extension TranscriptDetailView {
    static let repolishFailedNote = "沒有整理成，文字稿沒動。"
    static let repolishUnsavedNote = "整理好了但存不進去，文字稿沒動。"

    static func repolishMenuTitle(_ style: PolishStyle) -> String {
        "用「\(style.title)」再整理一次…"
    }

    static func repolishQuestion(_ style: PolishStyle) -> String {
        "用「\(style.title)」再整理一次？"
    }

    static let repolishedNote = "換成新整理的了，原本那份在版本紀錄。"

    /// 沒有更強的潤飾可換就不出現。
    @ViewBuilder
    var repolishMenuItem: some View {
        if let style = transcript.strongerPolishStyle {
            Button {
                isConfirmingRepolish = true
            } label: {
                Label(Self.repolishMenuTitle(style), systemImage: "wand.and.stars")
            }
            .disabled(isLocked)
        }
    }

    /// 包在這裡，主檔的 body 不用再長：按下去先問一次，沒成功用要按「好」才收的框講。
    func withRepolish(_ content: some View) -> some View {
        content
            .confirmationDialog(
                Self.repolishQuestion(transcript.strongerPolishStyle ?? .heavy),
                isPresented: $isConfirmingRepolish,
                titleVisibility: .visible
            ) {
                Button("再整理一次", action: repolish)
                Button("取消", role: .cancel) {}
            } message: {
                Text("現在的文字稿會換成新整理的，原本那份留在版本紀錄。會再送一次 Claude。")
            }
            .alert(
                repolishFailure ?? "",
                isPresented: Binding(
                    get: { repolishFailure != nil },
                    set: { isShown in
                        if !isShown {
                            repolishFailure = nil
                        }
                    }
                )
            ) {
                Button("好") {}
            }
    }

    /// 整理完的結局。成功就換上新的；沒成功文字稿沒動，講原因。
    func applyRepolish(_ outcome: TranscriptionQueue.Outcome?) {
        switch outcome {
        case let .finished(updated):
            transcript = updated
            draftEdit = updated.draftText ?? draftEdit
            showNote(Self.repolishedNote)
        case let .polishFailed(_, failure):
            repolishFailure = Self.rewriteFailureMessage(failure)
        case .draftNotSaved:
            repolishFailure = Self.repolishUnsavedNote
        case nil:
            break
        default:
            repolishFailure = Self.repolishFailedNote
        }
    }
}
