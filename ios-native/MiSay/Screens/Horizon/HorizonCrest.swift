import SwiftUI

/// 其他頁面那條弧線現在在哪（2026-12-27 米：「其它頁面是否也要依照E的風格重新設計一下」）。
/// 天空（`HorizonSky`）捲動時回報自己的底，底板（`horizonPage`）照著畫。
/// 只有底板讀它，捲動時整頁的內容不用重算。
@Observable
final class HorizonCrest {
    /// 弧頂離導覽列底下多遠；還沒量到之前先當成收在頂上。
    private(set) var top = Token.Horizon.pinnedTop
    /// 天空整塊捲走了，弧線停在頂上，內容從它底下過。
    private(set) var isPinned = false
    /// 天空的底、導覽列的底，都是螢幕座標。`List` 裡量自訂座標會從螢幕最上緣算起，
    /// `ScrollView` 從導覽列底下算起，差了一整條導覽列（2026-12-27 模擬器上弧線壓到字），所以都用螢幕座標再相減。
    @ObservationIgnored private var skyBottom: CGFloat?
    @ObservationIgnored private var barBottom: CGFloat = .zero
    @ObservationIgnored private var hasLeft = false

    func skyMoved(to bottom: CGFloat) {
        skyBottom = bottom
        hasLeft = false
        refresh()
    }

    /// 導覽列、搜尋列高度變了，或面板升起到定位。
    func barMoved(to bottom: CGFloat) {
        barBottom = bottom
        refresh()
    }

    /// 清單會把捲走的列收掉，收掉之後就不再回報，當成捲走了。
    func skyLeft() {
        hasLeft = true
        refresh()
    }

    /// 推進別頁、切分頁也會走 `skyLeft`；回來時天空沒移動就不會重新回報，要自己把弧線放回原位。
    func skyReturned() {
        hasLeft = false
        refresh()
    }

    private func refresh() {
        guard let skyBottom else {
            return
        }
        let bottom = hasLeft ? -CGFloat.infinity : skyBottom - barBottom
        // 捲走以後每一格都是同一個數，不用再通知底板重畫。
        let shown = max(bottom, Token.Horizon.pinnedTop)
        if shown != top {
            top = shown
        }
        let reachesTop = bottom <= Token.Horizon.pinnedTop
        if reachesTop != isPinned {
            isPinned = reachesTop
        }
    }
}

/// 弧線在某個寬度下的算式：兩端比弧頂低多少、進度要畫到幾成。純算式，有測試。
enum HorizonCurve {
    static func radius(width: CGFloat) -> CGFloat {
        width * Token.Horizon.raisedRadiusShare
    }

    /// 弧線在螢幕兩邊比弧頂低多少。
    static func sag(width: CGFloat) -> CGFloat {
        let radius = radius(width: width)
        let halfWidth = width / 2
        return radius - max(radius * radius - halfWidth * halfWidth, .zero).squareRoot()
    }

    /// `HorizonArc` 的一整條包含螢幕外看不到的兩端；進度只算看得到的那段，一半就停在正中間。
    static func arcShare(of progress: Double, width: CGFloat) -> Double {
        guard width > 0 else {
            return 0
        }
        let radius = radius(width: width)
        let visible = asin(Double(width / 2 / radius))
        let whole = asin(Double(min(1, (width / 2 + Token.Horizon.lineOverhang) / radius)))
        let clamped = min(max(progress, 0), 1)
        return (whole - visible + 2 * visible * clamped) / (2 * whole)
    }
}
