import CoreGraphics

/// 左右滑的三頁（2026-12-21 米：「想改成左右滑換頁」）：文字稿｜錄音｜設定，數字是從左到右的位置。
enum RootPage: Int {
    case transcripts = -1
    case home = 0
    case settings = 1

    /// 放手時照這個速度再滑多久，用來猜手指想去哪；輕輕甩一下也換得過去。
    static let projectionSeconds: CGFloat = 0.2

    /// `step` 是往哪邊換：-1 左邊那頁、1 右邊那頁。到底了就是 nil。
    func neighbor(_ step: Int) -> RootPage? {
        RootPage(rawValue: rawValue + step)
    }

    /// 手指往右是正的，露出來的是左邊那頁。只准露出這次要去的那一頁，不會滑過頭。
    static func clamped(translation: CGFloat, step: Int, width: CGFloat) -> CGFloat {
        step < 0 ? min(max(translation, 0), width) : max(min(translation, 0), -width)
    }

    /// 放手停在哪一頁：照速度算過去超過半頁就換，不到就彈回來。
    func landing(step: Int, translation: CGFloat, velocity: CGFloat, width: CGFloat) -> RootPage {
        let projected = (translation + velocity * Self.projectionSeconds) * CGFloat(-step)
        guard projected > width / 2 else {
            return self
        }
        return neighbor(step) ?? self
    }
}
