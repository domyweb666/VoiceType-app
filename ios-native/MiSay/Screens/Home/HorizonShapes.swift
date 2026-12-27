import SwiftUI

/// 地平線那個比螢幕寬的圓。圓頂與半徑都能動，升降時是同一個圓移過去（2026-12-27 米：「用 E 地平線」）。
struct HorizonDisc: Shape {
    var top: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, radius) }
        set {
            top = newValue.first
            radius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        Path(ellipseIn: CGRect(
            x: rect.midX - radius,
            y: rect.minY + top,
            width: radius * 2,
            height: radius * 2
        ))
    }
}

/// 圓邊看得到的那一段，從左邊畫到 `share` 成。整理中拿它當進度。
struct HorizonArc: Shape {
    var top: CGFloat
    var radius: CGFloat
    var share: Double

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, Double> {
        get { AnimatablePair(AnimatablePair(top, radius), share) }
        set {
            top = newValue.first.first
            radius = newValue.first.second
            share = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        // 剛排版時大小可能是 0，拿來除會算出畫不出來的角度。
        guard radius > 0, share > 0 else {
            return Path()
        }
        let halfWidth = rect.width / 2 + Token.Horizon.lineOverhang
        let half = asin(Double(min(1, halfWidth / radius)))
        // 正上方是 -90 度，角度變大是往右。
        let start = -Double.pi / 2 - half
        return Path { path in
            path.addArc(
                center: CGPoint(x: rect.midX, y: rect.minY + top + radius),
                radius: radius,
                startAngle: .radians(start),
                endAngle: .radians(start + 2 * half * min(share, 1)),
                clockwise: false
            )
        }
    }
}
