import SwiftUI
import VeggieKit

/// 「使用條款、隱私權政策」（開發者合約附件二 3.8(b)）。
struct PlusLinks: View {
    /// Apple 的標準使用條款。
    private static let termsURL = URL(
        string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
    )

    var body: some View {
        HStack(spacing: Token.Space.xxl) {
            if let url = Self.termsURL {
                link("使用條款", to: url)
            }
            if let url = VeggieConfig.misay.privacyURL {
                link("隱私權政策", to: url)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func link(_ title: String, to url: URL) -> some View {
        Link(destination: url) {
            Text(title)
                .font(Token.Fonts.footnote)
                .underline()
                .foregroundStyle(Token.Colors.textPrimary)
                .frame(minWidth: Token.Shape.minTap, minHeight: Token.Shape.minTap)
                .contentShape(Rectangle())
        }
    }
}
