import Foundation

/// 「新功能」頁要顯示的一版。
struct WhatsNew: Identifiable, Equatable {
    let version: String
    let items: [String]
    /// 測試區按出來的：停在設定頁也馬上升起。
    var isSimulated = false

    var id: String {
        version
    }
}
