@testable import MiSay
import os
import XCTest

/// 簽名與送出的排隊：順序、取消、送完就放、不重複放，還有不會卡死。
final class SendLineTests: XCTestCase {
    private let line = SendLine()
    private let order = OSAllocatedUnfairLock(initialState: [Int]())

    func test照先來後到_一次只進一個() async throws {
        let first = try await line.enter()
        var tasks: [Task<Void, Error>] = []
        for number in 1 ... 3 {
            tasks.append(join(number))
            try await waitUntil { self.line.waitingCount == number }
        }
        XCTAssertEqual(entered, [], "前面的還沒放，誰都不准進")

        first.end()
        for task in tasks {
            try await task.value
        }
        XCTAssertEqual(entered, [1, 2, 3])
        XCTAssertEqual(line.waitingCount, 0)
    }

    func test等的時候取消馬上離開_後面的照順序() async throws {
        let first = try await line.enter()
        let cancelled = join(1)
        try await waitUntil { self.line.waitingCount == 1 }
        let next = join(2)
        try await waitUntil { self.line.waitingCount == 2 }

        cancelled.cancel()
        do {
            try await cancelled.value
            XCTFail("取消的不該輪到")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(line.waitingCount, 1)

        first.end()
        try await next.value
        XCTAssertEqual(entered, [2])
    }

    func test還沒排就取消了_不會永遠等() async throws {
        let first = try await line.enter()
        let task = Task {
            try await waitUntil { Task.isCancelled }
            _ = try await line.enter()
        }
        task.cancel()
        let result = await task.result
        XCTAssertThrowsError(try result.get())
        XCTAssertEqual(line.waitingCount, 0)
        first.end()
    }

    func test放兩次只算一次() async throws {
        let first = try await line.enter()
        let second = Task { try await line.enter() }
        try await waitUntil { self.line.waitingCount == 1 }
        first.end()
        let holding = try await second.value

        let third = join(3)
        try await waitUntil { self.line.waitingCount == 1 }
        first.end()
        XCTAssertEqual(line.waitingCount, 1, "第一個再放一次，不能把第三個放進來")
        XCTAssertEqual(entered, [])

        holding.end()
        try await third.value
        XCTAssertEqual(entered, [3])
    }

    func test忘了放_位子不見時也會放() async throws {
        do {
            _ = try await line.enter()
        }
        try await join(1).value
        XCTAssertEqual(entered, [1])
    }

    func test正文送完就放_不等回覆() async throws {
        let bodyBytes: Int64 = 100
        let turn = try await line.enter()
        let watch = UploadWatch(bodyBytes: bodyBytes, turn: turn)
        let next = join(1)
        try await waitUntil { self.line.waitingCount == 1 }

        let session = FakeYuyinServer.session()
        defer { session.invalidateAndCancel() }
        let url = try XCTUnwrap(URL(string: "https://example.com"))
        let task = session.dataTask(with: url)
        report(sent: bodyBytes / 2, of: bodyBytes, to: watch, session: session, task: task)
        XCTAssertEqual(line.waitingCount, 1, "才送一半")
        report(sent: bodyBytes, of: bodyBytes, to: watch, session: session, task: task)
        try await next.value
        XCTAssertEqual(entered, [1])
        turn.end()
    }

    private var entered: [Int] {
        order.withLock { $0 }
    }

    private func join(_ number: Int) -> Task<Void, Error> {
        Task { [line, order] in
            let turn = try await line.enter()
            order.withLock { $0.append(number) }
            turn.end()
        }
    }

    private func report(
        sent: Int64,
        of total: Int64,
        to watch: UploadWatch,
        session: URLSession,
        task: URLSessionTask
    ) {
        watch.urlSession(
            session,
            task: task,
            didSendBodyData: sent,
            totalBytesSent: sent,
            totalBytesExpectedToSend: total
        )
    }

    /// 等另一個 Task 走到那一步；太久就算失敗，不讓測試卡住。
    private func waitUntil(_ isReady: () -> Bool) async throws {
        let maxChecks = 1000
        for _ in 0 ..< maxChecks where !isReady() {
            // 取消了也要等：有一條就是在等「被取消」。
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertTrue(isReady())
    }
}
