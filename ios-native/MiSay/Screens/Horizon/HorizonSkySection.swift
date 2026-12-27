import SwiftUI

/// 清單（`List`）最上面那塊天空（2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」）。
/// 自成一區、四邊不留白：弧線的位置與寬度都靠它量，清單預設的留白會把弧線往下推。
struct HorizonSkySection<Content: View>: View {
    var gap = Token.Horizon.raisedGap
    @ViewBuilder let content: () -> Content

    var body: some View {
        Section {
            HorizonSky(gap: gap, content: content)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .listSectionMargins(.all, .zero)
    }
}
