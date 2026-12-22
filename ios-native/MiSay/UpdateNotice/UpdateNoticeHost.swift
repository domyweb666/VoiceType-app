import SwiftUI

/// 掛在 App 最外層：畫面出來後查一次，有新版就在最上面多一張卡，剛更新完就升起新功能頁。
struct UpdateNoticeHost: ViewModifier {
    let model: UpdateNoticeModel
    let style: UpdateNoticeStyle
    /// App 說現在方不方便（例如正在錄音就不方便）。不方便時先收著，方便了才出現。
    let canPresent: Bool
    /// 停在首頁。在別頁（設定、貼金鑰）先等，回首頁才出現；測試區按出來的不用等。
    let isAtHome: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        // 卡片自己佔一塊、把內容往下推，不疊在原本的鈕上面。
        VStack(spacing: .zero) {
            if let notice = shownNotice {
                card(notice)
                    .transition(
                        reduceMotion
                            ? AnyTransition.opacity
                            : AnyTransition.move(edge: .top).combined(with: .opacity)
                    )
            }
            content
        }
        .background(style.colors.canvas)
        .animation(style.animation(reduceMotion), value: shownNotice)
        .sheet(item: shownWhatsNew) { whatsNew in
            WhatsNewView(
                appName: model.config.appName,
                whatsNew: whatsNew,
                style: style,
                onClose: model.dismissWhatsNew
            )
            .onAppear(perform: model.whatsNewShown)
        }
        .task { await model.checkForUpdate() }
    }

    private var shownNotice: UpdateNoticeModel.Notice? {
        guard canPresent, let notice = model.visibleNotice, isAtHome || notice.isSimulated else {
            return nil
        }
        return notice
    }

    private var presentableWhatsNew: WhatsNew? {
        guard canPresent, let whatsNew = model.whatsNew, isAtHome || whatsNew.isSimulated else {
            return nil
        }
        return whatsNew
    }

    private var shownWhatsNew: Binding<WhatsNew?> {
        Binding(
            get: { presentableWhatsNew },
            set: { shown in
                // 開錄把這頁收掉時還沒看完，留著等錄完；自己滑掉的才算看過。
                if shown == nil, presentableWhatsNew != nil {
                    model.dismissWhatsNew()
                }
            }
        )
    }

    private func card(_ notice: UpdateNoticeModel.Notice) -> some View {
        UpdateNoticeCard(
            appName: model.config.appName,
            version: notice.version,
            style: style,
            onOpenStore: {
                model.dismissNotice()
                if let url = notice.storeURL {
                    openURL(url)
                }
            },
            onDismiss: model.dismissNotice
        )
        .padding(.horizontal, style.metrics.screenMargin)
        .padding(.vertical, style.metrics.tight)
        .onAppear { model.noticeShown(notice) }
    }
}

extension View {
    func updateNotice(
        _ model: UpdateNoticeModel,
        style: UpdateNoticeStyle,
        canPresent: Bool,
        isAtHome: Bool
    ) -> some View {
        modifier(UpdateNoticeHost(
            model: model,
            style: style,
            canPresent: canPresent,
            isAtHome: isAtHome
        ))
    }
}
