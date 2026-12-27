@testable import MiSay
import XCTest

/// 2026-12-25：整理完，手機把超過 100 字的段補切開（純函式），還有整理那一步真的有接上。
/// 只准在模擬器跑：最後一條要用金鑰，每條開始前存、測完清掉。
@MainActor
final class ParagraphRecutTests: XCTestCase {
    private let keyStore = TestKeyStore()

    /// 四句，超過 100 字，每句都不到 40 字。
    private let longParagraph = """
    早上六點我帶著狗去河邊散步，風很大，路上一個人也沒有。\
    走到橋下的時候牠突然停下來，一直盯著草叢看，怎麼拉都不走。\
    我蹲下去撥開草，才發現裡面躲了一隻剛出生沒多久的小貓。\
    後來我用外套把牠包起來，抱去附近的動物醫院給醫生檢查。
    """

    /// 只有一句，超過 100 字，「，但是」「，所以」前後都夠長。
    private let longSentence = """
    這家麵店的老闆每天凌晨三點就起來熬湯，整條巷子都聞得到那個香味，\
    但是他從來不在門口掛招牌，也不接受任何雜誌的採訪，只跟熟客說哪一天有開，\
    所以第一次來的人常常在巷子裡繞了好幾圈，最後才在轉角的鐵門旁邊找到那個小小的入口。
    """

    override func setUp() async throws {
        try keyStore.save("sk-test-假金鑰-補切用")
        FakeOpenAIServer.reset()
    }

    override func tearDown() async throws {
        try keyStore.delete()
        FakeOpenAIServer.reset()
    }

    // MARK: - 切

    func test超過一百字的段照句尾切開_中間空一行() {
        let paragraphs = ParagraphRecut.recut(longParagraph).components(separatedBy: "\n\n")
        XCTAssertEqual(paragraphs.count, 2)
        XCTAssertTrue(paragraphs.allSatisfy { $0.hasSuffix("。") })
        XCTAssertEqual(paragraphs.joined(), longParagraph, "句子夠短就只插空行，標點也不動")
    }

    func test太長的句子在但是所以前面改成句號() {
        let result = ParagraphRecut.recut(longSentence)
        XCTAssertTrue(result.contains("那個香味。但是他從來不"))
        XCTAssertTrue(result.contains("哪一天有開。\n\n所以第一次來"))
        XCTAssertTrue(result.contains("起來熬湯，整條巷子"), "不是轉折的逗號不動")
    }

    func test切完去掉空白與逗號句號_字完全一樣() {
        for text in [longParagraph, longSentence, longParagraph + "\n\n" + longSentence] {
            let result = ParagraphRecut.recut(text)
            XCTAssertNotEqual(result, text)
            XCTAssertEqual(lettersOnly(result), lettersOnly(text))
        }
    }

    func test同一份再跑一次不會再變() {
        let once = ParagraphRecut.recut(longParagraph + "\n" + longSentence)
        XCTAssertEqual(ParagraphRecut.recut(once), once)
    }

    // MARK: - 不切

    func test剛好一百字不動_多一個字才切_空白不算字() {
        let half = String(repeating: "字", count: 49) + "。"
        let exact = half + " \u{3000}" + half
        XCTAssertEqual(ParagraphRecut.recut(exact), exact)
        XCTAssertEqual(ParagraphRecut.recut("多" + half + half), "多\(half)\n\n\(half)")
    }

    func test其他段與原本的換行一字不動() {
        let before = "短短一段，但是不用動。\n下一行\r\n\r\n\n\n"
        let after = "\n \n最後一段，所以也不動。\n"
        let result = ParagraphRecut.recut(before + longParagraph + after)
        XCTAssertEqual(result, before + ParagraphRecut.recut(longParagraph) + after)
        XCTAssertEqual(ParagraphRecut.recut(""), "")
    }

    func test沒有切點照原樣() {
        let noMarks = String(repeating: "字", count: 150)
        let onlyCommas = String(repeating: "一直講一直講，", count: 20)
        for text in [noMarks, onlyCommas] {
            XCTAssertEqual(ParagraphRecut.recut(text), text)
        }
    }

    func test因為雖然如果就算開頭的句子不從中間切() {
        for opening in ParagraphRecut.unfinishedOpenings {
            let text = opening + longSentence
            XCTAssertEqual(ParagraphRecut.recut(text), text)
        }
    }

    func test引號與括號裡面不切() {
        for (open, close) in [("「", "」"), ("『", "』"), ("（", "）"), ("\"", "\"")] {
            let text = "他說" + open + longParagraph + longSentence + close
            XCTAssertEqual(ParagraphRecut.recut(text), text)
        }
    }

    func test引號裡的問句後面還接著講_不從引號後面切() {
        let filler = String(repeating: "字", count: 60)
        let text = filler + "他問我「真的好嗎？」的時候" + filler + "。"
        XCTAssertEqual(ParagraphRecut.recut(text), text)
    }

    func testMarkdown的標題清單引用與程式碼區塊跳過() {
        for mark in ["# ", "- ", "* ", "1. ", "> "] {
            let text = mark + longParagraph
            XCTAssertEqual(ParagraphRecut.recut(text), text)
        }
        let code = "```swift\n\(longParagraph)\n\n\(longParagraph)\n```\n"
        XCTAssertEqual(
            ParagraphRecut.recut(code + longParagraph),
            code + ParagraphRecut.recut(longParagraph),
            "程式碼區塊關起來之後照切"
        )
    }

    // MARK: - 接在整理那一步

    func test兩種潤飾方式回來的稿都補切過() async {
        let body = #"{"content":[{"type":"text","text":""# + longParagraph
            + #""}],"stop_reason":"end_turn"}"#
        FakeOpenAIServer.reply = .http(status: 200, body: body)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeOpenAIServer.self]
        let client = ClaudeClient(session: URLSession(configuration: configuration))
        let queue = TranscriptionQueue(polisher: Polisher(client: client, route: { .ownKey }))

        for style in PolishStyle.allCases {
            let model = Polisher.tidyModel
            let result = await queue.polishChunk("口語", model: model, style: style, label: "測試")
            guard case let .success(draft) = result else {
                XCTFail("應該整理完，拿到 \(result)")
                continue
            }
            XCTAssertEqual(draft, ParagraphRecut.recut(longParagraph))
        }
    }

    private func lettersOnly(_ text: String) -> String {
        text.filter { !$0.isWhitespace && $0 != "，" && $0 != "。" }
    }
}
