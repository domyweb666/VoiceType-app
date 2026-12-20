@testable import MiSay
import SwiftUI
import XCTest

/// 2026-12-21：快速「新文稿 → 打字 → 返回」，清單把剛打好的那篇顯示成「沒有字」。
/// 清單回到畫面時讀的那次比詳情頁存檔早，所以離開後要補讀那一篇；清單手上是舊的時，點進去也不能蓋掉真的字。
/// 頁面真的推進去再退回來。只准在模擬器跑：會寫進文字稿資料夾，測完刪掉自己那幾篇。
@MainActor
final class LeavingDetailTests: XCTestCase {
    private let store = TranscriptStore()
    private let router = LeavingRouter()
    private lazy var queue = TranscriptionQueue()
    private var window: UIWindow?
    private var savedIDs: [UUID] = []
    private var leftID: UUID?
    private var textOnLeave: String?
    private var usedPlainEditor = true

    override func setUp() async throws {
        usedPlainEditor = AppSettings.shared.usesPlainEditor
        AppSettings.shared.usesPlainEditor = true
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
        AppSettings.shared.usesPlainEditor = usedPlainEditor
        for id in savedIDs {
            try? store.delete(id: id)
        }
    }

    func test打完馬上返回_叫清單補讀時字已經存好() async throws {
        let blank = Transcript.blankDraft()
        try save(blank)
        let textView = try await open(blank)
        type("剛打好的字", in: textView)
        XCTAssertEqual(try store.load(id: blank.id)?.draftText, "", "還沒停手一秒，這時清單讀到的是空的")

        try await goBack()
        XCTAssertEqual(leftID, blank.id)
        XCTAssertEqual(textOnLeave, "剛打好的字")
        let refreshed = try TranscriptListView.refreshed([blank], afterLeaving: blank.id)
        XCTAssertEqual(refreshed.map(\.draftText), ["剛打好的字"])
    }

    /// 清單回到畫面就重讀，那時詳情頁還在退場：先請它存好，才不會閃一下「沒有字」。
    func test清單重讀前先請開著的那頁存好_讀到的就是剛打的字() async throws {
        let blank = Transcript.blankDraft()
        try save(blank)
        let textView = try await open(blank)
        type("剛打好的字", in: textView)
        queue.saveOpenEditors()
        XCTAssertEqual(try store.load(id: blank.id)?.draftText, "剛打好的字")
        XCTAssertNotNil(queue.openEditors[blank.id], "只是先存，人可能還在這頁")

        type("剛打好的字，又多打幾個", in: textView)
        try await goBack()
        XCTAssertEqual(try store.load(id: blank.id)?.draftText, "剛打好的字，又多打幾個")
    }

    func test清單手上是空的_點進去是真的字_離開也不會蓋掉或刪掉() async throws {
        let stale = Transcript.blankDraft()
        var written = stale
        written.draftText = "真的字"
        try save(written)
        let textView = try await open(stale)
        try await waitUntil { textView.text == "真的字" }
        XCTAssertEqual(textView.text, "真的字")

        try await goBack()
        XCTAssertEqual(leftID, stale.id)
        XCTAssertEqual(try store.load(id: stale.id)?.draftText, "真的字")
    }

    /// 上一頁退到一半又點進同一篇：新的這頁先讀到空的，上一頁才把字存進去。
    func test打開後存檔才換成真的字_沒打字就離開_不動它() async throws {
        let blank = Transcript.blankDraft()
        try save(blank)
        _ = try await open(blank)
        var written = blank
        written.draftText = "真的字"
        try save(written)

        try await goBack()
        XCTAssertEqual(leftID, blank.id)
        XCTAssertEqual(try store.load(id: blank.id)?.draftText, "真的字")
    }

    func test打開後存檔才換成真的字_又打了字_真的字留成一版() async throws {
        let blank = Transcript.blankDraft()
        try save(blank)
        let textView = try await open(blank)
        var written = blank
        written.draftText = "真的字"
        try save(written)
        type("後來打的", in: textView)

        try await goBack()
        let stored = try XCTUnwrap(store.load(id: blank.id))
        XCTAssertEqual(stored.draftText, "後來打的")
        XCTAssertEqual(stored.versions?.map(\.text), ["真的字"])
    }

    func test離開後補讀_檔已經不在的拿掉_其他照舊() throws {
        let kept = Transcript(durationSeconds: 1, rawText: "別篇")
        try save(kept)
        let discarded = Transcript.blankDraft()
        let mergedAway = Transcript(durationSeconds: 1, rawText: "接回原篇的那段錄音")
        let refreshed = try TranscriptListView.refreshed(
            [discarded, mergedAway, kept],
            afterLeaving: discarded.id
        )
        XCTAssertEqual(refreshed.map(\.id), [kept.id])
    }
}

// MARK: - 工具

private extension LeavingDetailTests {
    func save(_ transcript: Transcript) throws {
        try store.save(transcript)
        savedIDs.append(transcript.id)
    }

    /// 推進去，等編輯框出現、那頁讀完存檔（讀完才會登記成正開著）。
    func open(_ transcript: Transcript) async throws -> ManuscriptTextView {
        router.path = [transcript.id]
        let pages = LeavingPages(router: router, transcript: transcript) { id in
            self.leftID = id
            self.textOnLeave = (try? self.store.load(id: id))?.draftText
        }
        .environment(queue)
        .environment(Recorder())
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let shown = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        shown.rootViewController = UIHostingController(rootView: pages)
        shown.makeKeyAndVisible()
        window = shown
        try await waitUntil { find(in: shown) != nil && queue.openEditors[transcript.id] != nil }
        return try XCTUnwrap(find(in: shown), "詳情頁裡找不到編輯框")
    }

    func goBack() async throws {
        router.path = []
        try await waitUntil { leftID != nil }
    }

    /// 走編輯框回報改字的那條路，畫面那份字才會跟著換。
    func type(_ text: String, in textView: ManuscriptTextView) {
        textView.text = text
        textView.delegate?.textViewDidChange?(textView)
    }

    func find(in view: UIView) -> ManuscriptTextView? {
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

    /// 最多等十秒；等不到就往下走，讓後面的斷言講哪裡不對。
    func waitUntil(_ isDone: () -> Bool) async throws {
        for _ in 0 ..< 100 where !isDone() {
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}

@Observable
private final class LeavingRouter {
    var path: [UUID] = []
}

/// 跟清單一樣：一疊頁面，詳情頁推進去、退回來。
private struct LeavingPages: View {
    @Bindable var router: LeavingRouter
    let transcript: Transcript
    let onLeave: (UUID) -> Void

    var body: some View {
        NavigationStack(path: $router.path) {
            Text("清單")
                .navigationDestination(for: UUID.self) { _ in
                    TranscriptDetailView(
                        transcript: transcript,
                        onDelete: { _ in },
                        onLeave: onLeave
                    )
                }
        }
    }
}
