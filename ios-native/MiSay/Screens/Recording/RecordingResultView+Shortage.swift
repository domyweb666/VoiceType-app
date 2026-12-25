import SwiftUI

/// 點數或免費字數不夠的結局（2026-12-25，只有走芋音伺服器才有）：字都在，不當成失敗。
extension RecordingResultView {
    /// 在編輯頁上錄的：字現在在哪裡。首頁錄的不用講。
    static func shortagePlace(isInEditor: Bool, isMerged: Bool, isWaiting: Bool) -> String? {
        guard isInEditor else {
            return nil
        }
        if isMerged {
            return "剛才錄的已經放回文稿裡。"
        }
        return isWaiting
            ? "口語稿等一下會放回文稿裡。"
            : "放不回原本那篇，另外存成一篇，在文字稿清單裡。"
    }

    /// 在編輯頁上錄的也不自己收：人要知道這次為什麼沒整理完。
    /// 重讀一次狀態，下次給多少才寫得出來。
    func showShortage(_ shortage: TidyShortage, for transcript: Transcript) {
        status = .outOfAllowance(transcript, shortage)
        Task { await PlusStore.shared.refreshStatus() }
    }

    func shortageStage(_ transcript: Transcript, _ shortage: TidyShortage) -> some View {
        let text = TidyShortageText(shortage, status: PlusStore.shared.status)
        let place = Self.shortagePlace(
            isInEditor: returningTo != nil,
            isMerged: isBackInDraft(transcript),
            isWaiting: willGoBack(transcript)
        )
        return Group {
            VStack(alignment: .leading, spacing: Token.Space.s) {
                Text(text.title)
                    .font(titleFont)
                    .foregroundStyle(Token.Colors.textPrimary)
                Text(text.lead)
                    .font(Token.Fonts.body)
                    .foregroundStyle(Token.Colors.textPrimary)
                gapLine
            }
            previewCard(PlainTextExport.opening(of: transcript.displayText))
            if let refill = text.refill {
                refillCard(refill)
            }
            if let place {
                message(place)
            }
        }
    }

    @ViewBuilder
    func shortageTray(_ transcript: Transcript, _ shortage: TidyShortage) -> some View {
        let text = TidyShortageText(shortage, status: PlusStore.shared.status)
        if returningTo == nil {
            Button(text.openTitle) { onOpenTranscript(transcript) }
                .buttonStyle(PrimaryButtonStyle())
        }
        if text.offersPlans {
            Button("看 Plus 方案") { plusRequest = .plans }
                .buttonStyle(TextButtonStyle())
        }
        Button("完成") { close() }
            .buttonStyle(TextButtonStyle())
    }

    private func refillCard(_ text: String) -> some View {
        message(text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Token.Space.l)
            .background(
                Token.Colors.rowBackground,
                in: RoundedRectangle(cornerRadius: Token.Shape.radiusRow, style: .continuous)
            )
    }
}
