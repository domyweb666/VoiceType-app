import Accessibility
import SwiftUI

/// 撈訊息、送訊息
extension SupportChatView {
    /// 先撈一次，之後隔幾秒一次。task 被取消（離開畫面、app 不在前景）迴圈就停
    func poll() async {
        guard scenePhase == .active else {
            return
        }
        await refresh()
        while !Task.isCancelled {
            try? await Task.sleep(for: SupportChatMetric.pollInterval(
                lastActivity: lastActivity,
                failed: pollFailed
            ))
            // 正在送的時候這一輪先不撈，免得同一則在畫面上出現兩次
            if !Task.isCancelled, !thread.isSending {
                await refresh()
            }
        }
    }

    /// 撈這張工單的新訊息。撈過官網就把這張記成讀過；設定頁的總數等回到清單頁重撈時更新。
    /// 新的一張還沒有 id，沒東西好撈
    func refresh() async {
        guard let conversationID else {
            return
        }
        do {
            let page = try await client.messages(
                conversationID: conversationID,
                after: thread.cursor
            )
            thread.merge(fetched: page.messages)
            keepDraft()
            if let ticket = page.conversation {
                ticketNo = ticket.ticketNo
            }
            now = Date()
            if !page.messages.isEmpty {
                lastActivity = now
            }
            phase = .ready
            if pollFailed {
                notice = nil
            }
            pollFailed = false
        } catch {
            let failure = SupportChatError.wrap(error)
            guard failure != .cancelled else {
                return
            }
            if thread.isEmpty, phase != .ready {
                phase = .failed(failure.userMessage)
            } else if !pollFailed {
                show(failure.userMessage)
            }
            pollFailed = true
        }
    }

    /// 按下傳送：還沒同意過就先問；同意過的先放上畫面標「傳送中」，清掉輸入框，再送
    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let picked = attachment
        guard !text.isEmpty || picked != nil, text.count <= SupportChatText.maxLength,
              !waitingForTicket
        else {
            return
        }
        guard consent.given else {
            askingConsent = true
            return
        }
        let item = thread.enqueue(
            text: text,
            jpeg: picked?.jpeg,
            preview: picked?.preview,
            at: Date()
        )
        draft = ""
        attachment = nil
        now = Date()
        lastActivity = now
        Task {
            await deliver(item)
        }
    }

    /// 送出去；成功換成官網回的那則，失敗標「沒送出去」（重送用同一個 client_id）。
    /// 新的一張送成功時，記下官網開的那張工單，之後送、撈都帶它的 id
    func deliver(_ item: SupportChatOutgoing) async {
        do {
            let response = try await client.send(item.draft, conversationID: conversationID)
            let message = response.message
            if conversationID == nil {
                // 之後的草稿改存在這張工單底下
                draftBox.save("", for: nil)
                conversationID = response.conversation.id
                ticketNo = response.conversation.ticketNo
            }
            if let path = message.attachmentURL, let preview = item.preview {
                SupportChatImageCache.store(preview, for: path)
            }
            thread.markSent(clientID: item.clientID, as: message)
            keepDraft(except: item.clientID)
            notice = nil
        } catch {
            thread.markFailed(clientID: item.clientID)
            let failure = SupportChatError.wrap(error)
            if failure != .cancelled {
                show(failure.userMessage)
            }
        }
    }

    func retry(_ clientID: String) {
        guard let item = thread.retry(clientID: clientID) else {
            return
        }
        Task {
            await deliver(item)
        }
    }

    /// 相簿選了一張：在背景壓成 JPEG，好了放進輸入列的預覽
    func preparePicked() {
        guard let item = pickedItem else {
            return
        }
        pickedItem = nil
        preparingImage = true
        Task {
            let prepared = await SupportChatImagePrep.attachment(from: item)
            preparingImage = false
            if let prepared {
                attachment = prepared
            } else {
                show(SupportChatText.pickFailed)
            }
        }
    }

    func openImage(_ image: UIImage) {
        viewing = SupportChatViewedImage(image: image)
    }

    /// 上方跳一句提示，語音朗讀也唸出來
    func show(_ message: String) {
        withAnimation(reduceMotion ? nil : SupportChatMetric.motion) {
            notice = message
        }
        AccessibilityNotification.Announcement(message).post()
    }

    /// 捲到最後一則。等版面排好（鍵盤升完）再捲，不然會差一截
    func scrollToEnd(_ proxy: ScrollViewProxy, to id: String?, delay: Duration = .zero) {
        guard let id else {
            return
        }
        Task {
            try? await Task.sleep(for: delay)
            withAnimation(reduceMotion ? nil : SupportChatMetric.motion) {
                proxy.scrollTo(id, anchor: .bottom)
            }
        }
    }
}
