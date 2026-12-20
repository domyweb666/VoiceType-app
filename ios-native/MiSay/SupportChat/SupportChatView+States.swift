import SwiftUI

/// 對話頁沒有訊息時的說明、撈不到時的畫面、上方的提示
extension SupportChatView {
    var emptyState: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: SupportChatMetric.gapL) {
                    Image(systemName: "text.bubble")
                        .font(.title)
                        .dynamicTypeSize(...SupportChatMetric.iconTypeCap)
                        .foregroundStyle(style.accent)
                        .frame(
                            width: SupportChatMetric.emptyIcon,
                            height: SupportChatMetric.emptyIcon
                        )
                        .background(style.surface, in: Circle())
                        .overlay {
                            Circle()
                                .stroke(style.separator, lineWidth: 1)
                        }
                        .accessibilityHidden(true)
                    Text(SupportChatText.emptyTitle)
                        .font(style.titleFont)
                        .foregroundStyle(style.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(SupportChatText.emptyBody)
                        .font(style.bodyFont)
                        .foregroundStyle(style.textPrimary)
                    Text(SupportChatText.emptyNote)
                        .font(style.footnoteFont)
                        .foregroundStyle(style.textSecondary)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, SupportChatMetric.gapXXL)
                .padding(.vertical, SupportChatMetric.gapXL)
                // 字不多時置中；字放大到超過一頁就能捲
                .frame(maxWidth: .infinity, minHeight: viewport.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    func failedView(_ message: String) -> some View {
        VStack(spacing: SupportChatMetric.gapL) {
            Text(message)
                .font(style.bodyFont)
                .foregroundStyle(style.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                phase = .loading
                Task {
                    await refresh()
                }
            } label: {
                Text(SupportChatText.retryLoad)
                    .font(style.bodyFont.weight(.semibold))
                    .foregroundStyle(style.accent)
                    .padding(.horizontal, SupportChatMetric.gapL)
                    .frame(minHeight: SupportChatMetric.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(SupportChatMetric.gapXXL)
    }

    @ViewBuilder var noticeBanner: some View {
        if let message = notice {
            Button {
                notice = nil
            } label: {
                Text(message)
                    .font(style.footnoteFont)
                    .foregroundStyle(style.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, SupportChatMetric.gapL)
                    .padding(.vertical, SupportChatMetric.gapS)
                    .frame(minHeight: SupportChatMetric.touch)
                    .background(style.surface, in: noticeShape)
                    .overlay {
                        noticeShape.stroke(style.separator, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, SupportChatMetric.gapL)
            .padding(.top, SupportChatMetric.gapS)
            .accessibilityHint(SupportChatText.dismissNotice)
            .transition(.opacity)
        }
    }

    private var noticeShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: SupportChatMetric.radius, style: .continuous)
    }
}
