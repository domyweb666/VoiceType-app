import PhotosUI
import SwiftUI

/// 對話還是空的時候畫面顯示哪一種；有訊息就一律顯示對話
enum SupportChatPhase: Equatable {
    case loading
    case ready
    case failed(String)
}

/// 一張工單的對話頁：沒有訊息時是說明，有訊息時是對話；最下面一排輸入列，鍵盤叫出來時跟著上來。
/// 從清單點某一張進來時帶那張的 id；按「回報新問題」進來時沒有 id，第一則送出後拿到官網開的那張，就變成那張的對話頁。
/// 開著時每 3 秒撈一次新訊息（安靜 5 分鐘後放慢），離開畫面或 app 不在前景就停
@MainActor
struct SupportChatView: View {
    let config: SupportChatConfig
    let style: SupportChatStyle

    /// 這一頁是哪張工單；nil＝新的一張，第一則還沒送成功
    @State var conversationID: String?
    /// 畫面標題的「#2」；新的一張是 nil
    @State var ticketNo: Int?

    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var thread = SupportChatThread()
    @State var phase = SupportChatPhase.loading
    /// 上一次撈失敗了：提示只跳一次，撈成功再收起
    @State var pollFailed = false
    /// 最近一次送出或收到訊息，決定多久撈一次
    @State var lastActivity = Date()
    /// 上方的提示（沒網路、沒送出去的原因）；點一下收起，連線恢復、送成功也會收起
    @State var notice: String?
    @State var draft = ""
    /// 上次打到一半的字放回來了。放回來之前不存，免得用空的蓋掉
    @State var draftRestored = false
    @State var attachment: SupportChatAttachment?
    @State var pickedItem: PhotosPickerItem?
    @State var preparingImage = false
    @State var viewing: SupportChatViewedImage?
    /// 第一次傳送前的同意框
    @State var askingConsent = false
    /// 算「今天」「昨天」用的現在時間；每次撈到、送出時更新，開著跨過午夜也會對
    @State var now = Date()
    @FocusState private var typing: Bool

    /// conversationID、ticketNo 都不給＝回報新問題
    init(
        config: SupportChatConfig,
        style: SupportChatStyle,
        conversationID: String? = nil,
        ticketNo: Int? = nil
    ) {
        self.config = config
        self.style = style
        _conversationID = State(initialValue: conversationID)
        _ticketNo = State(initialValue: ticketNo)
        // 新的一張沒東西好撈，直接顯示說明
        _phase = State(initialValue: conversationID == nil ? .ready : .loading)
    }

    var draftBox: SupportChatDraftBox {
        SupportChatDraftBox(appSlug: config.appSlug)
    }

    var consent: SupportChatConsent {
        SupportChatConsent(appSlug: config.appSlug)
    }

    var client: SupportChatClient {
        SupportChatClient(config: config)
    }

    /// 新的一張在第一則送成功之前不能再送：還沒有工單 id，再送一則官網會再開一張
    var waitingForTicket: Bool {
        conversationID == nil && thread.hasOutgoing
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(style.canvas)
            .safeAreaInset(edge: .bottom, spacing: .zero) {
                SupportChatInputBar(
                    text: $draft,
                    attachment: $attachment,
                    pickedItem: $pickedItem,
                    focus: $typing,
                    preparing: preparingImage,
                    locked: waitingForTicket,
                    style: style,
                    onSend: send
                )
            }
            .overlay(alignment: .top) {
                noticeBanner
            }
            .navigationTitle(SupportChatText.ticketTitle(ticketNo))
            .navigationBarTitleDisplayMode(.inline)
            // 回到前景時 id 變了會重跑（先撈一次）；離開畫面時自動取消
            .task(id: scenePhase) {
                await poll()
            }
            .onChange(of: pickedItem) {
                preparePicked()
            }
            .onAppear {
                SupportChatUnread.chatIsOpen = true
                restoreDraft()
            }
            .onChange(of: draft) {
                keepDraft()
            }
            .onDisappear {
                SupportChatUnread.chatIsOpen = false
            }
            .modifier(SupportChatConsentAlert(asking: $askingConsent) {
                consent.give()
                send()
            })
            .fullScreenCover(item: $viewing) { viewed in
                SupportChatImageViewer(image: viewed.image)
            }
    }

    @ViewBuilder private var content: some View {
        if !thread.isEmpty {
            conversation
        } else {
            switch phase {
            case .loading:
                ProgressView()
            case let .failed(message):
                failedView(message)
            case .ready:
                emptyState
            }
        }
    }

    private var conversation: some View {
        let rows = thread.rows(now: now, calendar: SupportChatDates.calendar)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: SupportChatMetric.gapM) {
                    ForEach(rows) { row in
                        rowView(row)
                    }
                }
                .padding(.horizontal, SupportChatMetric.gapL)
                .padding(.vertical, SupportChatMetric.gapM)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            // 新訊息進來（撈到的、自己送的）捲到底
            .onChange(of: rows.last?.id) { _, lastID in
                scrollToEnd(proxy, to: lastID)
            }
            .onChange(of: typing) { _, focused in
                if focused {
                    scrollToEnd(proxy, to: rows.last?.id, delay: SupportChatMetric.keyboardDelay)
                }
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: SupportChatRow) -> some View {
        switch row {
        case let .day(label):
            Text(label)
                .font(style.footnoteFont)
                .foregroundStyle(style.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.top, SupportChatMetric.gapS)
                .accessibilityAddTraits(.isHeader)
        case let .message(message):
            SupportChatMessageRow(
                message: message,
                client: client,
                style: style,
                onOpenImage: openImage
            )
        case let .outgoing(item):
            SupportChatOutgoingRow(
                item: item,
                style: style,
                onRetry: { retry(item.clientID) },
                onOpenImage: openImage
            )
        }
    }
}
