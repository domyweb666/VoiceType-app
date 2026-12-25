import SwiftUI

/// 使用者按了跟 Plus 有關的東西，想看哪一種。
enum PlusDeskRequest: Equatable {
    case plans
    case status
}

extension View {
    /// 每個會開付費頁的畫面掛一個（掛在整頁，不掛在會消失的那一列），按了把 `request` 設成要看的那種。
    /// 頁裡升起來的頁要自己掛，不然會被蓋住。走自己金鑰時設了也不理。
    /// `onClosed` 在那張頁收好之後叫；為了開錄才收掉的不叫。
    func plusDesk(
        _ request: Binding<PlusDeskRequest?>,
        onClosed: @escaping () -> Void = {}
    ) -> some View {
        modifier(PlusDesk(request: request, onClosed: onClosed))
    }
}

/// 真的要升起來的那一張。
enum PlusDeskPage: String, Identifiable {
    case paywall
    case status
    case unsupportedDevice

    /// 已經訂了就看訂閱狀態，不再賣一次。讀不到價格照樣開付費頁，由那頁講、給「再試一次」。
    init(for request: PlusDeskRequest, isSubscribed: Bool, canTranscribe: Bool) {
        if request == .status || isSubscribed {
            self = .status
        } else {
            self = canTranscribe ? .paywall : .unsupportedDevice
        }
    }

    var id: String {
        rawValue
    }
}

/// 蓋在頁面下緣的那一條。
enum PlusDeskStrip: Equatable {
    case recording
    case askReminder

    private static let noteSeconds: Double = 5
    /// 這條有鈕要按，留久一點；沒理它的人，首頁狀態條到時候照樣會講。
    private static let questionSeconds: Double = 30

    var message: String {
        switch self {
        case .recording: "正在錄音，錄完再看。"
        case .askReminder: "試用快到期時，要發一則通知給你嗎？"
        }
    }

    var actionTitle: String? {
        switch self {
        case .recording: nil
        case .askReminder: "要，發通知給我"
        }
    }

    var seconds: Double {
        switch self {
        case .recording: Self.noteSeconds
        case .askReminder: Self.questionSeconds
        }
    }
}

/// 錄音優先：正在錄（暫停也算）只出一條字；付費頁開著時有人要開錄，先收掉再錄。
/// 開著的時候跟錄音面板一樣向 `RecordingLauncher` 報到，它會把那個請求留著，等這張收好才開。
private struct PlusDesk: ViewModifier {
    @Binding var request: PlusDeskRequest?
    let onClosed: () -> Void
    /// 不是每個掛的地方都有錄音機，沒有就當沒在錄。
    @Environment(Recorder.self) private var recorder: Recorder?
    @State private var page: PlusDeskPage?
    @State private var strip: PlusDeskStrip?
    /// 還在問 Apple、看機型。
    @State private var isOpening = false
    @State private var panelID = UUID()

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { stripLine }
            .sheet(item: $page, onDismiss: closed) { shown in
                pageView(shown)
                    .onAppear { RecordingLauncher.shared.panelOpened(panelID) }
                    .onDisappear { RecordingLauncher.shared.panelClosed(panelID) }
            }
            .onChange(of: request, initial: true) { _, asked in
                if let asked {
                    request = nil
                    open(asked)
                }
            }
            .onChange(of: RecordingLauncher.shared.request) { _, asked in
                if asked != nil {
                    isOpening = false
                    page = nil
                }
            }
            .task(id: strip) { await hideStripLater() }
            .onDisappear {
                isOpening = false
                strip = nil
            }
    }

    @ViewBuilder
    private func pageView(_ shown: PlusDeskPage) -> some View {
        switch shown {
        case .paywall:
            PaywallView()
        case .status:
            NavigationStack {
                PlusStatusView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { page = nil }
                                .tint(Token.Colors.link)
                        }
                    }
            }
        case .unsupportedDevice:
            UnsupportedDeviceView()
        }
    }

    private var stripLine: some View {
        VStack(spacing: .zero) {
            if let strip {
                StatusStrip(
                    glyph: .note,
                    message: strip.message,
                    actionTitle: strip.actionTitle,
                    action: allowReminder,
                    isFloating: true
                )
                .padding(.horizontal, Token.Space.screen)
                .padding(.bottom, Token.Space.s)
                .transition(.stripSlide)
            }
        }
        .stripSlides(on: strip)
    }

    private func open(_ asked: PlusDeskRequest) {
        let store = PlusStore.shared
        guard store.route == .server, page == nil, !isOpening else {
            return
        }
        guard !isRecording else {
            strip = .recording
            return
        }
        isOpening = true
        Task {
            await store.ready()
            let canTranscribe = await AppleTranscriber.isSupported()
            // 等的時候離開這頁、有人要開錄，就不開了。
            guard isOpening else {
                return
            }
            isOpening = false
            guard !isRecording else {
                strip = .recording
                return
            }
            strip = nil
            page = PlusDeskPage(
                for: asked,
                isSubscribed: store.subscription != nil,
                canTranscribe: canTranscribe
            )
        }
    }

    private var isRecording: Bool {
        recorder?.isRecording == true
    }

    /// 剛開始試用、還沒問過通知權限的人，付費頁收掉之後問一次。
    private func closed() {
        if RecordingLauncher.shared.request == nil {
            onClosed()
        }
        let store = PlusStore.shared
        guard store.asksAboutReminder else {
            return
        }
        store.asksAboutReminder = false
        guard RecordingLauncher.shared.request == nil, !isRecording else {
            return
        }
        Task {
            if await TrialReminder().isPermissionUndecided() {
                strip = .askReminder
            }
        }
    }

    private func allowReminder() {
        strip = nil
        Task { await TrialReminder().requestPermission(for: PlusStore.shared) }
    }

    private func hideStripLater() async {
        guard let shown = strip else {
            return
        }
        try? await Task.sleep(for: .seconds(shown.seconds))
        if !Task.isCancelled {
            strip = nil
        }
    }
}
