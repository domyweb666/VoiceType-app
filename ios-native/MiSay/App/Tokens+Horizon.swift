import SwiftUI

/// 「地平線」的顏色與數字（2026-12-27 米：「用 E 地平線」；其他頁面也照這套）。
/// 比例照設計稿（402 × 874 點）換算，畫面不寫死座標；`Tokens.swift` 快到 300 行，所以另開一檔。
/// 設計代號抄本 `.uiux/05-設計代號/Tokens.swift` 不收這塊。
extension Token {
    enum Horizon {
        /// 圓裡的淡紫底。主字壓上去 14:1
        static let ground = Color("地平線-淡紫")
        /// 圓的粗邊、錄音鈕外圈、走過的進度、弧頂那顆勾的底
        static let line = Color("地平線-深紫")
        /// 還沒走到的進度、還沒播到的聲音條；裝飾
        static let track = Color("地平線-未走")
        /// 圓外三圈細弧；裝飾
        static let ring = Color("地平線-弧線")
        /// 淡紫上的次要字：平常的灰壓上去只有 4.7:1，換深一點的，6:1
        static let groundSecondary = Color("地平線-次字")

        /// 設計稿的寬，弧線的距離與起伏照螢幕寬放大縮小
        static let designWidth: CGFloat = 402
        /// 低的圓：圓頂在螢幕幾成高、半徑是螢幕寬的幾倍
        static let lowTopShare: CGFloat = 518 / 874
        static let lowRadiusShare: CGFloat = 332 / 402
        /// 升高的圓：平緩的弧。圓頂照標題的高度走，最高、最低各到螢幕幾成
        static let raisedRadiusShare: CGFloat = 900 / 402
        static let raisedTopMinShare: CGFloat = 188 / 874
        static let raisedTopMaxShare: CGFloat = 0.36
        static let lineWidth: CGFloat = 9
        /// 進度弧線的兩端藏在螢幕外多遠，圓頭才不會露出來
        static let lineOverhang: CGFloat = 14
        /// 其他頁面捲上去以後，弧頂停在導覽列底下多遠
        static let pinnedTop: CGFloat = 6
        /// 其他頁面天空裡的大標與大數字，畫面用 @ScaledMetric 包
        static let pageTitleSize: CGFloat = 30
        static let pageNumberSize: CGFloat = 76
        /// 同意頁剛打開時多高：標題、說明、兩顆鈕都放得下
        static let consentHeight: CGFloat = 460
        /// 空清單「去錄音」那顆多寬
        static let emptyActionWidth: CGFloat = 200
        /// 付費頁選中的方案那圈深紫粗框
        static let selectedLine: CGFloat = 3
        /// 圓頂到錄音鈕上緣
        static let buttonDrop: CGFloat = 76

        /// 停止鈕裡的圓角方塊
        static let stopGlyph: CGFloat = 48
        static let radiusStopGlyph: CGFloat = 11
        /// 左右兩樣（標記重點、已標幾個）比停止鈕的上緣低多少
        static let markDrop: CGFloat = 74
        /// 鈕旁邊那幾個短詞不能換行擠到鈕：放不下就縮，最多縮到幾成
        static let labelMinScale: CGFloat = 0.5
        /// 弧頂那顆打勾的圓
        static let badge: CGFloat = 56
        /// 升高的圓與上面的字之間
        static let raisedGap = Space.xl

        /// 待機與整理中的大字、錄音中的計時，畫面用 @ScaledMetric 包
        static let headlineSize: CGFloat = 40
        static let clockSize: CGFloat = 96
        static func headline(_ size: CGFloat) -> Font {
            Fonts.timer(size).weight(.heavy)
        }

        /// 完成的白卡最多看幾行、先取幾個字來排
        static let previewLines = 12
        static let previewCharacters = 600

        /// 圓升降（秒）；減少動態時直接換
        static let riseSeconds = 0.5
        static func rise(_ reduce: Bool) -> Animation? {
            reduce ? nil : .smooth(duration: riseSeconds)
        }

        /// 內容淡入淡出；減少動態時直接換
        static func swap(_ reduce: Bool) -> Animation? {
            reduce ? nil : .easeInOut(duration: Motion.modeSwitch)
        }

        /// 弧線畫多寬（從圓頂往兩邊各幾弧度）、一條取幾個點
        static let ringSpan = 0.62
        static let ringSteps = 120
        /// 起伏往兩邊收掉多快
        static let ringFade = 2.2
        /// 減少動態時的音量弧：線寬、沒聲音時剩多短
        static let levelLineWidth: CGFloat = 6
        static let levelMinShare = 0.02
        /// 三圈細弧，由外往內畫；越裡面越濃越粗。流的方向一正一負，才不會一起往同一邊跑
        static let rings = [
            HorizonRing(
                gap: 124, spread: 24, amplitude: 30, frequency: 11, phase: 1.2, speed: 1.6,
                restOpacity: 0.16, opacity: 0.22, lineWidth: 2
            ),
            HorizonRing(
                gap: 80, spread: 12, amplitude: 26, frequency: 13, phase: 0.4, speed: -2,
                restOpacity: 0.32, opacity: 0.45, lineWidth: 2.5
            ),
            HorizonRing(
                gap: 40, spread: 4, amplitude: 20, frequency: 15, phase: 2.1, speed: 2.6,
                restOpacity: 0.55, opacity: 0.85, lineWidth: 3
            ),
        ]
    }

    /// 圓外其中一圈細弧的樣子（`Horizon.rings`）
    struct HorizonRing {
        /// 靜止時離圓邊多遠
        let gap: CGFloat
        /// 聲音最大時再往外散多遠、上下起伏多高
        let spread: CGFloat
        let amplitude: CGFloat
        /// 起伏多密、從哪裡開始彎、流多快（負的往反方向）
        let frequency: Double
        let phase: Double
        let speed: Double
        let restOpacity: Double
        let opacity: Double
        let lineWidth: CGFloat
    }
}
