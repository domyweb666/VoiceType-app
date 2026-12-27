import SwiftUI

/// 大標加下面幾行小字，錄完之後的每個畫面共用。半頁面板靠左、完成的勾放在大標左邊；
/// 首頁地平線（2026-12-27）置中、字重一點，勾畫在弧頂上（`HorizonBackdrop`），這裡就不再畫一顆。
struct RecordingHeader<Details: View>: View {
    let title: String
    let font: Font
    var hasCheck = false
    @ViewBuilder let details: Details

    @Environment(\.horizon) private var horizon

    var body: some View {
        VStack(alignment: horizon == nil ? .leading : .center, spacing: Token.Space.s) {
            HStack(spacing: Token.Space.s) {
                if hasCheck, horizon == nil {
                    Image(systemName: "checkmark.circle.fill")
                        .font(Token.Fonts.icon)
                        .foregroundStyle(Token.Colors.accent)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(horizon == nil ? font : font.weight(.heavy))
                    .foregroundStyle(Token.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            details
        }
    }
}
