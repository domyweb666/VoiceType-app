@testable import MiSay
import XCTest

/// 首頁地平線的版面算式（2026-12-27 米：「用 E 地平線」）。畫面好不好看只有米在真機看得到。
@MainActor
final class HorizonMetricsTests: XCTestCase {
    /// 設計稿那支、iPhone SE、最大那支。
    private let design = HorizonMetrics(
        size: CGSize(width: 402, height: 874),
        topInset: 62,
        bottomInset: 83
    )
    private let small = HorizonMetrics(
        size: CGSize(width: 375, height: 667),
        topInset: 20,
        bottomInset: 83
    )
    private let large = HorizonMetrics(
        size: CGSize(width: 440, height: 956),
        topInset: 62,
        bottomInset: 83
    )

    private var all: [HorizonMetrics] {
        [design, small, large]
    }

    func test圓在低處的位置照設計稿() {
        XCTAssertEqual(design.discTop(in: .idle), 518, accuracy: 0.5)
        XCTAssertEqual(design.discRadius(in: .idle), 332, accuracy: 0.5)
        XCTAssertEqual(design.buttonTop, 594, accuracy: 0.5)
        XCTAssertEqual(small.discTop(in: .idle), 395.3, accuracy: 0.5)
    }

    func test每種螢幕錄音鈕都在圓裡_也不碰到分頁列() {
        for metrics in all {
            let bottom = metrics.buttonTop + Token.Shape.recordTap
            XCTAssertLessThanOrEqual(bottom, metrics.size.height - metrics.bottomInset)
            XCTAssertGreaterThan(
                metrics.buttonTop,
                metrics.lowTop + Token.Horizon.lineWidth + Token.Space.xl
            )
        }
    }

    /// 分頁列收起來之後，標記重點那一欄（圓加下面的小字）放得進停止鈕底下剩的地方。
    func test每種螢幕錄音中下面那排都放得下() {
        for metrics in all {
            let homeIndicator: CGFloat = metrics.size.height > 700 ? 34 : 0
            let room = metrics.size.height - homeIndicator - metrics.buttonTop
            let marks = Token.Horizon.markDrop + Token.Shape.markCircle
                + Token.Space.xs + Token.Shape.minTap
            XCTAssertGreaterThanOrEqual(room, marks)
        }
    }

    func test待機和錄音中的鈕同一個位置() {
        let scenes: [HorizonScene] = [.idle, .listening, .working(progress: 0)]
        for metrics in all {
            for scene in scenes {
                let top = metrics.topInset + metrics.skyHeight(in: scene)
                    + metrics.gapBelowSky(in: scene)
                XCTAssertEqual(top, metrics.buttonTop, accuracy: 0.01)
            }
        }
    }

    func test天空的字停在最外圈弧線上面() throws {
        let outer = try XCTUnwrap(Token.Horizon.rings.first)
        for metrics in all {
            let resting = metrics.ringPoints(outer, loudness: 0, seconds: 0).map(\.y).min()
            XCTAssertLessThan(metrics.skyBottom(in: .idle), try XCTUnwrap(resting))
            for second in 0 ..< 8 {
                let loud = metrics.ringPoints(outer, loudness: 1, seconds: Double(second))
                XCTAssertLessThan(
                    metrics.skyBottom(in: .listening),
                    try XCTUnwrap(loud.map(\.y).min())
                )
            }
        }
    }

    func test弧線畫滿螢幕寬_沒聲音時是一條乾淨的弧() {
        for metrics in all {
            for ring in Token.Horizon.rings {
                let points = metrics.ringPoints(ring, loudness: 0, seconds: 3)
                XCTAssertLessThan(points.first?.x ?? 1, 0)
                XCTAssertGreaterThan(points.last?.x ?? 0, metrics.size.width)
                let centerY = metrics.lowTop + metrics.lowRadius
                for point in points {
                    let reach = hypot(point.x - metrics.size.width / 2, point.y - centerY)
                    XCTAssertEqual(reach, metrics.ringRadius(ring), accuracy: 0.01)
                }
            }
        }
    }

    func test升高的圓照標題讓位_但有上下限() {
        let short = HorizonScene.raised(skyHeight: 0, isDone: false)
        XCTAssertEqual(design.discTop(in: short), 188, accuracy: 0.5)
        XCTAssertEqual(small.discTop(in: short), 143.5, accuracy: 0.5)

        let title = HorizonScene.raised(skyHeight: 180, isDone: false)
        XCTAssertEqual(design.discTop(in: title), 62 + 180 + Token.Space.xl, accuracy: 0.5)
        XCTAssertEqual(design.skyHeight(in: title), 180, accuracy: 0.5, "標題剛好放得下")

        let huge = HorizonScene.raised(skyHeight: 900, isDone: false)
        for metrics in all {
            XCTAssertEqual(
                metrics.discTop(in: huge),
                metrics.size.height * Token.Horizon.raisedTopMaxShare,
                accuracy: 0.5
            )
        }
    }

    func test弧頂有勾時標題再讓半顆() {
        let plain = design.skyBottom(in: .raised(skyHeight: 0, isDone: false))
        let done = design.skyBottom(in: .raised(skyHeight: 0, isDone: true))
        XCTAssertEqual(plain - done, Token.Horizon.badge / 2, accuracy: 0.01)
    }

    func test還沒排版時高度不會是負的() {
        let empty = HorizonMetrics(size: .zero, topInset: 0, bottomInset: 0)
        let scenes: [HorizonScene] = [
            .idle,
            .listening,
            .working(progress: 0.5),
            .raised(skyHeight: 0, isDone: true),
        ]
        for scene in scenes {
            XCTAssertGreaterThanOrEqual(empty.skyHeight(in: scene), 0)
            XCTAssertGreaterThanOrEqual(empty.gapBelowSky(in: scene), 0)
        }
    }

    func test進度弧線從左邊畫到右邊() {
        let rect = CGRect(x: 0, y: 0, width: 402, height: 874)
        XCTAssertTrue(HorizonArc(top: 518, radius: 332, share: 0).path(in: rect).isEmpty)

        let half = HorizonArc(top: 518, radius: 332, share: 0.5).path(in: rect).boundingRect
        XCTAssertLessThan(half.minX, 0)
        XCTAssertEqual(half.maxX, 201, accuracy: 1)
        XCTAssertEqual(half.minY, 518, accuracy: 1)

        let full = HorizonArc(top: 518, radius: 332, share: 1).path(in: rect).boundingRect
        XCTAssertLessThan(full.minX, 0)
        XCTAssertGreaterThan(full.maxX, 402)
    }
}
