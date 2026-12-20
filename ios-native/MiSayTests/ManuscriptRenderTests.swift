@testable import MiSay
import SwiftUI
import XCTest

/// 2026-12-20 編輯框裡疊了標記之後，字要照樣畫得出來（v0.2.7 白畫面那種事不能再有），
/// 而且沒有掉回舊的排版引擎。做法照 `EditorRenderTests`，那個檔快到 300 行所以另開。
@MainActor
final class ManuscriptRenderTests: XCTestCase {
    private let sample = "等一下我就是，東西提交完之後我去睡覺。\n\n睡飽之後就洗澡，洗完澡，就趕快散步。\n\n寫完心理法則。"
    private var window: UIWindow?
    private var transcriptID: UUID?

    /// 改了字會自動存：先把頁收掉，再刪掉這條存進去的那篇。
    override func tearDown() async throws {
        window?.rootViewController = nil
        window?.isHidden = true
        settle()
        window = nil
        if let transcriptID {
            try TranscriptStore().delete(id: transcriptID)
        }
    }

    func test加上剛補的_字還在_打字時跟著挪_刪掉就收() throws {
        let (window, textView) = try openDetail()
        let part = (sample as NSString).range(of: "睡飽之後就洗澡，洗完澡，就趕快散步。")
        textView.showAdded([part])
        settle()
        let label = try XCTUnwrap(marker("剛補的", in: textView))
        XCTAssertFalse(label.isHidden)
        XCTAssertGreaterThan(label.frame.width, 0)
        XCTAssertGreaterThan(darkPixelCount(in: window, inside: textView), 200, "字不見了")
        XCTAssertNotNil(textView.textLayoutManager, "掉回 TextKit 1 了")

        let before = label.frame.minY
        type("多一行\n多兩行\n" + sample, in: textView)
        settle()
        XCTAssertGreaterThan(label.frame.minY, before)

        type("整篇換掉", in: textView)
        XCTAssertNil(marker("剛補的", in: textView))
    }

    func test加上上次停在這裡_字還在_一改字就拿掉() throws {
        let (window, textView) = try openDetail()
        textView.showResume(at: 3)
        settle()
        XCTAssertEqual(marker("上次停在這裡", in: textView)?.isHidden, false)
        XCTAssertGreaterThan(darkPixelCount(in: window, inside: textView), 200, "字不見了")
        XCTAssertNotNil(textView.textLayoutManager, "掉回 TextKit 1 了")

        type(sample + "多寫", in: textView)
        XCTAssertNil(marker("上次停在這裡", in: textView))
    }

    // MARK: 幫手

    private func openDetail() throws -> (UIWindow, ManuscriptTextView) {
        let settings = AppSettings.shared
        let previous = settings.usesPlainEditor
        settings.usesPlainEditor = true
        defer { settings.usesPlainEditor = previous }
        var transcript = Transcript(durationSeconds: 60, rawText: "口語", draftText: sample)
        transcript.goalCharacters = 10
        let detail = NavigationStack {
            TranscriptDetailView(transcript: transcript, onDelete: { _ in })
        }
        .environment(TranscriptionQueue())
        .environment(Recorder())
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = UIHostingController(rootView: detail)
        window.makeKeyAndVisible()
        self.window = window
        transcriptID = transcript.id
        window.layoutIfNeeded()
        settle()
        let textView = try XCTUnwrap(find(in: window), "詳情頁裡找不到編輯框")
        return (window, textView)
    }

    /// 走編輯框回報改字的那條路，畫面那份字才會跟著換，不會又被推回原本的。
    private func type(_ text: String, in textView: ManuscriptTextView) {
        textView.text = text
        textView.delegate?.textViewDidChange?(textView)
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    }

    private func find(in view: UIView) -> ManuscriptTextView? {
        if let textView = view as? ManuscriptTextView {
            return textView
        }
        for subview in view.subviews {
            if let found = find(in: subview) {
                return found
            }
        }
        return nil
    }

    private func marker(_ title: String, in textView: UITextView) -> UILabel? {
        textView.subviews.compactMap { $0 as? UILabel }.first { $0.text == title }
    }

    /// 灰階低於一半的點（白底上的黑字）。
    private func darkPixelCount(in window: UIWindow, inside view: UIView) -> Int {
        let region = view.convert(view.bounds, to: window).intersection(window.bounds)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard let cgImage = image.cgImage, let data = cgImage.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data)
        else {
            return 0
        }
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        var count = 0
        for row in Int(region.minY) ..< min(cgImage.height, Int(region.maxY)) {
            for column in Int(region.minX) ..< min(cgImage.width, Int(region.maxX)) {
                let offset = row * cgImage.bytesPerRow + column * bytesPerPixel
                let sum = (0 ..< 3).reduce(0) { $0 + Int(bytes[offset + $1]) }
                if sum / 3 < 128 {
                    count += 1
                }
            }
        }
        return count
    }
}
