import SwiftUI

/// 鍵盤上那顆「潤飾這段」，兩種編輯框共用。訂了 Plus 的，選單最上面先寫這段扣幾點；
/// 免費版按了不開選單，直接交給 `onPlans`。
struct PassageRewriteMenu: View {
    /// 選起來、會送出去的那段；沒選是 nil。
    let passage: String?
    /// 後面那個是選單上寫的點數。
    let onChoose: (PassageRewriteKind, Int?) -> Void
    let onPlans: () -> Void

    var body: some View {
        let quote = PlusQuote.current
        let points = cost(in: quote)
        let note = quote.passageNote(points)
        if quote.needsPlan {
            Button(action: onPlans) {
                AIPassageLabel()
            }
            .accessibilityLabel(quote.spoken("潤飾這段", points: nil))
        } else {
            Menu {
                if let note {
                    Section(note) {
                        kinds(points: points, isEnabled: quote.canAfford(points))
                    }
                } else {
                    kinds(points: points, isEnabled: true)
                }
            } label: {
                AIPassageLabel()
            }
            .accessibilityValue(note ?? "")
        }
    }

    private func kinds(points: Int?, isEnabled: Bool) -> some View {
        ForEach(PassageRewriteKind.allCases) { kind in
            Button {
                onChoose(kind, points)
            } label: {
                Label(kind.menuTitle, systemImage: kind.systemImage)
            }
            .disabled(!isEnabled)
        }
    }

    /// 太長的不會送，不寫點數。
    private func cost(in quote: PlusQuote) -> Int? {
        guard let passage, passage.count <= PassageRewriteKind.maxPassageCharacters else {
            return nil
        }
        return quote.points(for: .passage, text: passage)
    }
}
