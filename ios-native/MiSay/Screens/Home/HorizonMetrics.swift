import SwiftUI

/// 地平線的版面算式（2026-12-27 米：「用 E 地平線」）。座標從螢幕最上緣算起，含安全區。
/// 圓、弧線、鈕、上面的字都從這裡拿位置：待機的錄音鈕和錄音中的停止鈕才會是同一個位置，
/// 不受分頁列收起來影響。純算式，有測試。
struct HorizonMetrics: Equatable {
    /// 整個螢幕，含安全區。
    let size: CGSize
    let topInset: CGFloat
    /// 分頁列在的時候底下被佔掉多高。錄音時分頁列收起來，還是用這個數。
    let bottomInset: CGFloat

    private typealias Design = Token.Horizon

    /// 弧線的距離與起伏跟著螢幕寬放大縮小。
    var scale: CGFloat {
        size.width / Design.designWidth
    }

    var lowTop: CGFloat {
        size.height * Design.lowTopShare
    }

    var lowRadius: CGFloat {
        size.width * Design.lowRadiusShare
    }

    /// 錄音鈕、停止鈕的上緣。矮螢幕照比例放會碰到分頁列，往上讓。
    var buttonTop: CGFloat {
        let lowest = size.height - bottomInset - Token.Space.l - Token.Shape.recordTap
        return min(lowTop + Design.buttonDrop, lowest)
    }

    // MARK: - 圓

    func discTop(in scene: HorizonScene) -> CGFloat {
        guard case let .raised(skyHeight, _) = scene else {
            return lowTop
        }
        // 標題多高圓就讓多低，但最多到螢幕三成多，下面的內容和鈕才有地方放。
        let wanted = topInset + skyHeight + raisedGap(in: scene)
        let highest = size.height * Design.raisedTopMinShare
        let lowest = size.height * Design.raisedTopMaxShare
        return min(max(wanted, highest), lowest)
    }

    func discRadius(in scene: HorizonScene) -> CGFloat {
        guard case .raised = scene else {
            return lowRadius
        }
        return size.width * Design.raisedRadiusShare
    }

    /// 弧頂有那顆勾時，上面的字要再讓半顆。
    private func raisedGap(in scene: HorizonScene) -> CGFloat {
        scene.isDone ? Design.raisedGap + Design.badge / 2 : Design.raisedGap
    }

    // MARK: - 圓上面的天空

    /// 天空裡的字最低到哪。有細弧時要停在最外圈起伏到最高的地方之上，字才不會壓到線。
    func skyBottom(in scene: HorizonScene) -> CGFloat {
        switch scene {
        case .idle, .listening:
            lowTop - ringReach(isMoving: scene == .listening) * scale - Token.Space.s
        case .working:
            lowTop - Design.raisedGap
        case .raised:
            discTop(in: scene) - raisedGap(in: scene)
        }
    }

    func skyHeight(in scene: HorizonScene) -> CGFloat {
        max(skyBottom(in: scene) - topInset, .zero)
    }

    /// 天空的底到圓裡第一樣東西：低的圓是鈕，升高的圓要等弧線的兩端也過了，內容才不會壓到線。
    func gapBelowSky(in scene: HorizonScene) -> CGFloat {
        guard case .raised = scene else {
            return max(buttonTop - topInset - skyHeight(in: scene), .zero)
        }
        let radius = discRadius(in: scene)
        let halfWidth = min(size.width / 2, radius)
        let sag = radius - (radius * radius - halfWidth * halfWidth).squareRoot()
        return raisedGap(in: scene) + sag + Design.lineWidth
    }

    private func ringReach(isMoving: Bool) -> CGFloat {
        let reaches = Design.rings.map { ring in
            isMoving ? ring.gap + ring.spread + ring.amplitude : ring.gap
        }
        return reaches.max() ?? .zero
    }

    // MARK: - 圓外的細弧

    /// 一圈細弧要連的點。`loudness` 0～1：0 是一條乾淨的弧，越大聲散得越遠、起伏越高。
    func ringPoints(
        _ ring: Token.HorizonRing,
        loudness: Double,
        seconds: Double
    ) -> [CGPoint] {
        let rise = loudness * Double(scale)
        let base = Double(ringRadius(ring)) + Double(ring.spread) * rise
        let wave = Double(ring.amplitude) * rise
        let centerX = Double(size.width) / 2
        let centerY = Double(lowTop + lowRadius)
        return (0 ... Design.ringSteps).map { step -> CGPoint in
            let position = 2 * Double(step) / Double(Design.ringSteps) - 1
            let angle = position * Design.ringSpan
            let wiggle = sin(ring.frequency * angle + ring.phase + seconds * ring.speed)
            let fade = pow(cos(angle * Design.ringFade), 2)
            let radius = base + wave * wiggle * fade
            return CGPoint(x: centerX + radius * sin(angle), y: centerY - radius * cos(angle))
        }
    }

    /// 靜止時的半徑。
    func ringRadius(_ ring: Token.HorizonRing) -> CGFloat {
        lowRadius + ring.gap * scale
    }
}
