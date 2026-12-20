import Foundation

/// 「新功能」頁要顯示的一版。
struct WhatsNew: Identifiable, Equatable {
    let version: String
    let items: [String]

    var id: String {
        version
    }
}
