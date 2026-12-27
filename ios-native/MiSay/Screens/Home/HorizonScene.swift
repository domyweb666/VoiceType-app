import SwiftUI

/// 地平線現在是哪個樣子（2026-12-27 米：「用 E 地平線」）。
/// 圓只有一個，畫在首頁最底層；上面換內容時由內容回報要哪個樣子，圓自己移過去，看起來才是同一個圓在升降。
enum HorizonScene: Equatable {
    /// 待機：圓在低處，三圈細弧靜止。
    case idle
    /// 錄音中：圓不動，細弧照音量起伏。
    case listening
    /// 整理中：圓邊就是進度，0～1。
    case working(progress: Double)
    /// 有內容要看：圓升高，讓開上面 `skyHeight` 高的標題。`isDone` 時弧頂多一顆勾。
    case raised(skyHeight: CGFloat, isDone: Bool)

    var hasRings: Bool {
        self == .idle || self == .listening
    }

    var isWorking: Bool {
        if case .working = self {
            return true
        }
        return false
    }

    var isDone: Bool {
        if case .raised(skyHeight: _, isDone: true) = self {
            return true
        }
        return false
    }

    /// 深紫那條從左邊畫到幾成。不是整理中就整條都是深紫。
    var lineShare: Double {
        if case let .working(progress) = self {
            return progress
        }
        return 1
    }
}

/// 首頁交給錄音那一套內容的東西。拿得到就是首頁原地版，照地平線排；
/// 文字稿頁「接著錄」的半頁面板拿不到（nil），維持原來的長相。
struct HorizonContext {
    let metrics: HorizonMetrics
    let scene: Binding<HorizonScene>
}

private struct HorizonKey: EnvironmentKey {
    static let defaultValue: HorizonContext? = nil
}

extension EnvironmentValues {
    var horizon: HorizonContext? {
        get { self[HorizonKey.self] }
        set { self[HorizonKey.self] = newValue }
    }
}

extension View {
    /// 這塊內容要圓變成什麼樣子。
    func reportsScene(_ scene: HorizonScene, to horizon: HorizonContext) -> some View {
        onChange(of: scene, initial: true) { _, shown in
            horizon.scene.wrappedValue = shown
        }
    }
}

/// 次要字：半頁面板用平常的灰；首頁壓在淡紫上，換深一點的才讀得清楚。
struct GroundSecondaryStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.horizon == nil
            ? Token.Colors.textSecondary
            : Token.Horizon.groundSecondary
    }
}
