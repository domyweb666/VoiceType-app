import SwiftUI

/// 米說 設計代號（2026-11-14，v3.0 domy-design）
///
/// 規則：畫面程式只准用這裡的語意代號（Token.*）。色碼、字級、間距、動畫數字
/// 只准出現在這個檔案、`DomyTokens.swift` 與顏色資源裡。提交前自動檢查會擋（見 使用規則.md 最後一節）。
///
/// 數字來源：多米所有 App 共用的 domy-design 1.1.0（金棕 Theme）。字級、間距、圓角、尺寸、
/// 陰影、按下的回饋直接讀 `DomyTokens`（從 domy-design 複製來的，不要手改）；顏色放在顏色資源，
/// 淺深兩組抄自 domy 的 tokens.json，增加對比那組是米說自己加的（domy 沒有）。
/// 色碼與對比全列在 contrast-pairs.json、對比檢查表.md。
///
/// 這份是源頭；`ios-native/MiSay/App/Tokens.swift` 是逐字抄本，兩邊要一模一樣。
/// v3.0（2026-11-14）：米說「參考 domy-design 重新設計全部 UI」。主要按鈕從玉米黃改金棕底白字，
/// 玉米黃只留給錄音大鈕；能按的字改深金（金棕在爆米花底上只有 4.42:1）；錄音中從紅改金棕；
/// 卡片圓角 16 → 20、正文行高照 domy；錄音鈕拿掉上亮下暗那圈，外環改淡金。分頁列照舊用系統的。
/// v4.0（2026-12-10）：米說「改成紅黑色系」「改成紅按鈕，顯眼」。整個 App 固定深色，黑底配紅；
/// 錄音大鈕與能按的字改紅，刪除與失敗改橘（不跟紅撞）。顏色資源淺深兩組填同一套黑紅。
/// v5.0（2026-12-15）：米選配色「E 紙白配紅」。整個 App 改固定淺色：紙白底 FAF7F2、白卡、深字 1C1A17，
/// 能按的字跟主字同色，紅 E5322B 只給錄音鈕與主要動作，刪除與失敗回到 C4372C。淺深兩組填同一套，增加對比那組各調深一級。
/// v2.0（2026-11-07）：統一風格，爆米花底、快門式錄音鈕。v1.1（2026-10-31）：排版。
///
/// ⚠️ 會過時：@ScaledMetric、.sensoryFeedback、彈簧的 duration/bounce 寫法、
/// 系統文字樣式名稱，引用前查證（書的查證日期 2026-10）。需要 iOS 17。
enum Token {
    /// 顏色（值放在 Assets.xcassets，每色淺色／深色／增加對比各一組；色碼見 contrast-pairs.json）
    enum Colors {
        /// 底
        static let groupedBackground = Color("底-群組") // domy canvas.warm F7F4EC / 14130F
        static let rowBackground = Color("底-列") // domy surface：卡片、錄音面板底
        /// domy surfaceMuted：首頁統計那行、面板裡的預覽卡 EFEBE3 / 2C2C2E
        static let sunkenBackground = Color("底-凹槽")
        static let separator = Color("分隔線") // domy separator
        /// 字
        static let textPrimary = Color("文字-主") // 1D1D1F / F5F5F7
        static let textSecondary = Color("文字-次") // 66666D / A1A1A8
        /// domy textTertiary：列右邊的箭頭，裝飾用，不當字
        static let textTertiary = Color("文字-三")
        /// domy strong。所有能按的字、工具列、開關、返回鈕 7A5916 / E6C277
        static let link = Color("強調-深")
        /// domy accent。只當填色與圖示：主要按鈕底、停止鈕、波形、錄音中外環 916B1B / D9AE4E
        static let accent = Color("強調-可點")
        /// 壓在 `accent` 上的字與圖形 FFFFFF / 2B2006
        static let onAccent = Color("強調-上字")
        /// domy soft：潤飾方式膠囊、錄音中膠囊、圖示圓的底、錄音鈕待機外環 F1E6CC / 3A2F17
        static let accentSoft = Color("強調-淡")
        /// domy tint：統計卡的底 FBF7ED / 211B10
        static let accentTint = Color("強調-底")
        static let danger = Color("警示-文字") // domy destructive C4372C / FF6B5E，只給刪除與失敗
        static let dangerSoft = Color("警示-淡") // 刪除鈕的淡紅底
        /// 錄音大鈕的紅色圓盤（2026-12-10 紅黑色系：玉米黃換成紅）E5322B
        static let actionFill = Color("動作-底紅")
        static let actionInk = Color("動作-字紅") // 壓在紅上的白 FFFFFF
        /// 錄音大鈕的外圈（2026-12-15 快門鈕：跟主字同色 1C1A17）；裝飾，不入對比表
        static let actionRing = Color("動作-外環")
        /// 陰影的底色；透明度在 `Elevation`
        static let shadow = DomyTokens.Neutral.shadow
        /// 錄音中（domy：進行中用產品色實心，不用紅）
        static let recordingFill = Color("強調-可點")
        static let recordingGlyph = Color("強調-上字")
        static let waveform = Color("強調-可點")
        /// 0E2206，底是 9CC46A→6E9C3E 漸層（白字只有 2.00:1）
        static let pendingTileInk = Color("方塊-待轉字")
        /// 請 AI 看整篇 R-C（2026-11-28）：托盤正在講的那一處卡點，塗玉米黃配深字（設計稿 R-C5）。
        /// 錄音大鈕以外第二個用玉米黃的地方；淺深色同一組，深字壓玉米黃兩邊都讀得清楚。其他卡點用 `accentSoft`
        static let reviewMarkCurrent = Color("動作-底紅")
        static let reviewMarkCurrentInk = Color("動作-字紅")
    }

    /// 文字（domy 的字級，全部是系統文字樣式，跟著動態字級走；不寫死字級）
    enum Fonts {
        static let largeTitle = DomyTokens.TypeScale.largeTitle.font // 「文字稿」「設定」大標
        static let statValue = DomyTokens.TypeScale.title1.font // 統計卡的大數字
        static let sectionTitle = DomyTokens.TypeScale.title3.font // 「今天」「本週」、首頁提示第一行
        static let rowTitle = DomyTokens.TypeScale.headline.font // 列標題、主要按鈕與文字鈕的字
        static let body = DomyTokens.TypeScale.body.font // 文字稿正文、列預覽
        static let callout = DomyTokens.TypeScale.callout.font // 膠囊裡的字（潤飾方式、錄音中）
        static let secondary = DomyTokens.TypeScale.subheadline.font // 說明第二行、狀態條
        static let footnote = DomyTokens.TypeScale.footnote.font // 列上面的日期、區段下方說明
        static let icon = Font.title2 // 圖示圓裡的圖示、工具列、完成那個勾
        /// 請 AI 看整篇 R-C：唯讀稿子最上面那行標題（設計稿 22 粗體）
        static let reviewTitle = DomyTokens.TypeScale.title2.font
        /// 錄音計時：畫面用 @ScaledMetric(relativeTo: .largeTitle) 包 `timerSize` 再丟進 `timer(_:)`。
        /// 2026-11-27 米選錄音畫面 B 版「上面看、下面按」：計時放大當主角，48 → 64。
        static let timerSize: CGFloat = 64
        static func timer(_ size: CGFloat) -> Font {
            Font.system(size: size, weight: .bold).monospacedDigit()
        }

        /// 文字稿頁底下工具膠囊的小字（2026-12-15 米：「選單排版我覺得很醜」）：
        /// 比原本的 footnote 小一級，像 iOS 26 分頁列的字，圖示才是主角
        static let actionBarLabel = DomyTokens.TypeScale.caption.font
    }

    /// 間距（domy 的刻度）。靠近文字的間距在畫面裡用 @ScaledMetric(relativeTo:) 包一次，跟著字級放大
    enum Space {
        static let xs = DomyTokens.Space.s1 // 4
        static let s = DomyTokens.Space.s2 // 8
        static let m = DomyTokens.Space.s3 // 12
        static let l = DomyTokens.Space.s4 // 16：卡片內距、分隔線左縮
        static let screen = DomyTokens.Size.screenMargin // 20：畫面左右邊距、統計卡內距
        static let xl = DomyTokens.Space.s6 // 24：面板左右內距
        static let xxl = DomyTokens.Space.s8 // 32
        /// 編輯框左右外距：框裡自己還有約 5 點內距，加起來字離螢幕邊約 21 點，跟標題的 20 點對齊（米 2026-11-27：太貼邊）。
        static let editorSide = DomyTokens.Space.s4 // 16
        static let editorBottom = DomyTokens.Space.s12 // 48：文字稿最後一行底下留的白，不貼著鍵盤那一排
        static let lineSpacing = DomyTokens.TypeScale.body.lineSpacing // 正文行高 26
    }

    /// 形狀。按鈕一律 Capsule()，沒有數字
    enum Shape {
        static let radiusRow = DomyTokens.Radius.xl // 20：卡片、狀態條、統計卡
        static let radiusField = DomyTokens.Radius.md // 12：首頁統計那行、輸入框
        static let radiusSheet = DomyTokens.Radius.xxl // 24：錄音面板上緣
        /// 請 AI 看整篇（R-C）下半部白色托盤的上緣圓角。錄音畫面底下原本也是一塊白色托盤，
        /// 2026-12-15 米說不喜歡那個白框，拿掉了；現在只剩 `ReviewSheet+Tray` 用
        static let radiusTray = DomyTokens.Radius.xxl // 24
        static let radiusStopGlyph = DomyTokens.Radius.sm // 停止鈕中間那個方形的角
        static let hairline = DomyTokens.Size.hairline // 統計卡的細框
        static let minTap = DomyTokens.Size.touch // 44：一般點擊範圍底線、文字鈕高度
        static let primaryTap = DomyTokens.Size.button // 52：主要按鈕高度，整寬膠囊
        static let pickerHeight = DomyTokens.Size.pickerHeight // 34：潤飾方式膠囊
        static let iconCircle = DomyTokens.Size.emptyIcon // 64：面板頂上的圖示圓
        static let stopTap: CGFloat = 80 // 錄音停止鈕（米說自己的，domy 沒有）
        static let stopGlyph: CGFloat = 28 // 停止鈕中間的方形
        /// 停止鈕外面那圈淡金線：脹到最大時的直徑是 80 + 12 × 2 = 104（B 版設計稿）
        static let stopRingLine: CGFloat = 2
        /// 2026-11-27 B 版：錄音鈕從畫面正中央收進底部托盤，整顆縮小（不再照 domy 的 hero 216／180）。
        /// 2026-12-10 米：「改成紅按鈕，顯眼」：112 → 128，圓盤改紅。
        /// 2026-12-15 米選「2 快門」（畫布 recbtn-r2）：外圈 116、線寬 5，紅圓盤 92，圈與盤之間留 7 的縫
        static let recordTap: CGFloat = 116 // 錄音鈕連外圈
        static let recordDisc: CGFloat = 92 // 裡面那顆紅圓盤
        static let recordRing: CGFloat = 5 // 外圈線寬
        static let recordGlyph: CGFloat = 40 // 圓盤中間的麥克風（舊的系統圖示，錄音面板還在用）
        /// 鍵盤上「潤飾這段」那顆膠囊的高（原本也是底下動作列圖示膠囊的高，那排 2026-12-15 改掉了）
        static let actionBarIconHeight: CGFloat = 32
        /// B 版托盤左邊「標記重點」那顆淡金圓
        static let markCircle: CGFloat = 56
        /// B 版上半部的聲波：一排直條，高度是這塊的高（半頁面板矮，用 `primaryTap`）
        static let stageWaveHeight: CGFloat = 140
        /// 聲波每根條的寬（2026-12-15 換 B 款「中間往兩邊的對稱粗條」：3 → 6，粗一點才不稀疏）
        static let waveBarWidth: CGFloat = 6
        /// B 版整理中的段數進度條（每段一格）
        static let progressBarHeight: CGFloat = 8
        static let cornWidth: CGFloat = 88 // 空清單那根玉米
        static let cornHeight: CGFloat = 112
        /// 請 AI 看整篇 R-C：托盤「要 AI 看哪一樣？」三列左邊的淡金小圓（設計稿 36）
        static let reviewKindCircle = DomyTokens.Size.buttonCompact // 36
        /// R-C 三種切換膠囊上「這種有結果了」那個小點
        static let reviewDot: CGFloat = 6
        /// R-C 稿子上「AI 看的開頭」「標題換成」那圈虛線：畫 4、空 3（線寬用 `hairline`）
        static let reviewFrameDash: [CGFloat] = [4, 3]
        /// 文字稿頁底下工具膠囊（2026-12-15）圖示那格的高：複製、匯出、接著錄三個圖示高矮不一，
        /// 放進一樣高的格子，下面的字才對得齊。畫面用 @ScaledMetric 包，跟著字級放大
        static let actionBarGlyph: CGFloat = 24
    }

    /// 陰影：domy 兩級。錄音大鈕與浮在清單上的狀態條用第 2 級，導覽列的白圓鈕與請 AI 看整篇的托盤用第 1 級
    enum Elevation {
        static let stripShadowOpacity = DomyTokens.Elevation.level2.opacity
        static let stripShadowRadius = DomyTokens.Elevation.level2.radius
        static let stripShadowY = DomyTokens.Elevation.level2.y
        /// 請 AI 看整篇的白色托盤（`ReviewSheet+Tray`）：淡淡一層，看得出跟上面的稿子分開就好。
        /// 錄音畫面的托盤 2026-12-15 拿掉白底，連陰影一起不用了
        static let trayShadowOpacity = DomyTokens.Elevation.level1.opacity
        static let trayShadowRadius = DomyTokens.Elevation.level1.radius
        static let trayShadowY = DomyTokens.Elevation.level1.y
        /// 文字稿頁底下的工具膠囊（iOS 17～25；iOS 26 用系統的玻璃）：頁面是白的，淡淡一層看得出浮在稿子上就好
        static let actionBarShadowOpacity = DomyTokens.Elevation.level1.opacity
        static let actionBarShadowRadius = DomyTokens.Elevation.level1.radius
        static let actionBarShadowY = DomyTokens.Elevation.level1.y
    }

    /// 動態（事件命名；每個都有減少動態版，是替換不是關掉）
    enum Motion {
        static func recordPress(_ reduce: Bool) -> Animation {
            reduce
                ? .easeOut(duration: DomyTokens.Motion.pressDuration)
                : .snappy // 2026-11-22 照手感指南：按壓、小變化用系統的 snappy
        }

        static let recordPressScale = DomyTokens.Motion.pressScale // 減少動態時不縮放，改變淡
        static func sheetRise(_ reduce: Bool) -> Animation {
            reduce ? .easeInOut(duration: 0.2) : .smooth // 轉場用系統的 smooth
        }

        static let waveformHz: Double = 20 // 減少動態時改成固定位置的音量條
        static let recordingPulse: Double = 1.4 // 秒；減少動態時不脈動
        static let modeSwitch: Double = 0.25 // 首頁待機與錄音中互換的淡入淡出
        static let toastSeconds: Double = 4 // 解鎖成就的提示停多久自己收
        static let pressedOpacity = DomyTokens.Motion.pressedOpacity // 膠囊與文字鈕按下去變淡
        static let disabledOpacity: Double = 0.4 // 停用的鈕
        /// 請 AI 看整篇 R-C：AI 看稿的時候上面的稿子淡下去，看得出在等（設計稿 R-C2）。不是動畫，減少動態照用
        static let reviewRunningOpacity: Double = 0.45
        /// 按鈕樣式共用：停用最淡，按下次之，平常不透明
        static func buttonOpacity(isEnabled: Bool, isPressed: Bool) -> Double {
            if !isEnabled {
                return disabledOpacity
            }
            return isPressed ? pressedOpacity : 1
        }
    }

    /// 觸覺（事件命名；每種事件只對應一種）
    /// 錄音鈕的光暈與聲波透明度（2026-11-26 米：鈕要讓人想按、錄音時看得出在收聲音）。裝飾，不入對比表。
    enum Halo {
        static let stopRingOpacity: Double = 0.35 // B 版停止鈕外圈的淡金線
        /// B 版整理中：正在轉的那一格（轉好的是實心金棕，還沒輪到的是灰）
        static let workingCellOpacity: Double = 0.45
    }

    enum Haptics {
        static let recordStart: SensoryFeedback = .start
        static let recordStop: SensoryFeedback = .stop
        static let transcriptReady: SensoryFeedback = .success
        static let failed: SensoryFeedback = .warning
        static let copied: SensoryFeedback = .impact(weight: .light)
        static let deleted: SensoryFeedback = .impact(weight: .light) // 刪掉一筆（11/22）
        static let reordered: SensoryFeedback = .selection // 大綱搬好一段
    }

    /// 錄音聲波（2026-12-15 米：「中間的那個音波，有沒有比較好看的呈現方式」）：四款比較稿選 B，
    /// 中間往兩邊的對稱粗條。整排跟著現在的音量一起長高變矮，中間高兩邊低；不講時縮成中間一小撮矮條。
    /// 數字照比較稿（.uiux/12-0.3.2介面/音波四款.html，不進 git）調出來，改了要回比較稿看一次。
    enum Waveform {
        static let barCount = 31 // 奇數，中間正好一根
        /// 小於這個音量當沒聲音（房間的底噪），條才不會一直抖
        static let noiseGate = 0.02
        /// 音量開這個次方再畫：講話大多落在 0.1～0.5，直接畫太矮
        static let loudnessCurve = 0.65
        /// 衝上去馬上到，退下來每一格（1/20 秒）剩這麼多，條不會一下有一下沒有
        static let release = 0.8
        /// 每離中間一根，紋路往前取 1.5 格的音量，整排才不會一樣高
        static let historyStep = 1.5
        /// 紋路最少佔幾成：那一格剛好沒聲音的條也不會掉到底，整排不會斷成好幾塊
        static let textureFloor = 0.55
        /// 算紋路時「最近最大聲」的下限，很小聲時紋路不會被放大成亂跳
        static let texturePeakFloor = 0.05
        /// 最邊邊那根最多長到中間的幾成（中間是 1，往兩邊照 cos² 變小）
        static let edgeReach = 0.08
        /// 不講時中間那一撮：佔半邊的幾成、中間那根多高
        static let restSpan = 0.42
        static let restPeak: CGFloat = 20
        /// 比這矮的條淡一點，從無到有慢慢浮出來，邊邊不會變成一排點
        static let fadeHeight: CGFloat = 16
    }

    /// 成就區（2026-12-15 米：「成就參考豆鍵，要有貼紙然後放在最上方」）：設定頁頂上那張卡、所有成就、單張詳情。
    /// 深紫自成一塊，固定深色不跟系統（像豆鍵用深綠）；色碼照畫給米看的設計稿（10-配色與選單-0.3）。
    enum Achievements {
        static let top = fixed(0x4A2E86) // 深紫漸層上
        static let bottom = fixed(0x26143F) // 深紫漸層下
        static let background = LinearGradient(
            colors: [top, bottom],
            startPoint: .top,
            endPoint: .bottom
        )
        static let cream = fixed(0xF3EAFE) // 奶油色字，壓深紫 12:1 以上
        static let creamSecondary = cream.opacity(0.7)
        static let creamTertiary = cream.opacity(0.45)
        static let gold = fixed(0xF3C969) // 進度環、日期膠囊、「新」、「所有成就」的圖示、關閉鈕
        static let onGold = fixed(0x2A1740) // 壓在金色上的字
        static let card = Color.white.opacity(0.07) // 深紫上的小卡
        static let separator = cream.opacity(0.13)
        static let silhouette = Color.white.opacity(0.15) // 沒拿到的貼紙：同一張圖壓成白剪影
        static let ringTrack = gold.opacity(0.22)
        static let glare = Color.white // 大貼紙上跟著角度走的反光
        static let stickerShadow = Color.black.opacity(0.36)
        static let stageGlow = cream.opacity(0.16) // 詳情頁貼紙後面那團光；沒拿到的淡一點
        static let stageGlowLocked = cream.opacity(0.05)

        static let stripCardWidth: CGFloat = 128 // 設定頁那排小卡
        static let stripSticker: CGFloat = 88
        static let gridSticker: CGFloat = 116 // 所有成就的格子
        static let detailStickerMax: CGFloat = 290 // 詳情頁大貼紙最大邊長
        static let detailStageMin: CGFloat = 160
        static let toastSticker = DomyTokens.Size.touch // 44：錄音頁解鎖提示裡的小貼紙
        static let scoreSize: CGFloat = 64 // 所有成就頁的大數字，畫面用 @ScaledMetric 包
        static let pillLine: CGFloat = 1.5 // 詳情頁日期膠囊的框線
        /// 貼紙的影子、進度環，都照貼紙邊長的比例
        static let shadowRadius: CGFloat = 0.035
        static let shadowY: CGFloat = 0.04
        static let ringSize: CGFloat = 0.42
        static let ringLine: CGFloat = 0.06
        static func ringText(_ stickerSize: CGFloat) -> Font {
            Font.system(size: stickerSize * 0.14, weight: .bold).monospacedDigit()
        }

        static func score(_ size: CGFloat) -> Font {
            Font.system(size: size, weight: .bold)
        }

        /// 大貼紙：沒人碰時微微斜放（度）；拖著轉最多幾度；手指移一點轉幾度
        static let restTiltX: Double = 6
        static let restTiltY: Double = -12
        static let restRotation: Double = -4
        static let tiltLimit: Double = 34
        static let tiltPerPoint: Double = 0.3
        static let perspective: CGFloat = 0.6
        /// 新拿到的「啪」貼上來：從大一點、斜一點、高一點、透明的樣子開始
        static let stickFromScale: CGFloat = 1.4
        static let stickFromRotation: Double = -16
        static let stickFromOffset: CGFloat = -36
        static let settle = Animation.spring(duration: 0.5, bounce: 0.3) // 放手彈回原本的角度
        /// 等全螢幕蓋上來再貼
        static let stick = Animation.spring(duration: 0.62, bounce: 0.35).delay(0.2)

        private static func fixed(_ hex: UInt32) -> Color {
            Color(
                red: Double((hex >> 16) & 0xFF) / 255,
                green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255
            )
        }
    }
}

/// 角色色（不進介面語意層：不當文字色、不當按鈕色）。玉米插圖只在文字稿空清單
enum CharacterPalette {
    static let cornKernel = Color(red: 0.95, green: 0.76, blue: 0.31) // 玉米粒
    static let cornKernelShade = Color(red: 0.85, green: 0.65, blue: 0.18) // 玉米粒的暗面
    static let cornHusk = Color(red: 0.43, green: 0.61, blue: 0.24) // 玉米葉
    static let popcorn = Color(red: 1.00, green: 0.97, blue: 0.88) // 爆米花
}
