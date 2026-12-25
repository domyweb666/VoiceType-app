import StoreKit
import SwiftUI

extension View {
    /// 「沒有找到訂閱」那個框，和系統的訂閱管理畫面。付費頁、訂閱狀態頁、機型不支援頁共用。
    func plusAccountDialogs(
        showsNothingFound: Binding<Bool>,
        managesSubscriptions: Binding<Bool>
    ) -> some View {
        modifier(
            PlusAccountDialogs(
                showsNothingFound: showsNothingFound,
                managesSubscriptions: managesSubscriptions
            )
        )
    }
}

private struct PlusAccountDialogs: ViewModifier {
    @Binding var showsNothingFound: Bool
    @Binding var managesSubscriptions: Bool

    func body(content: Content) -> some View {
        content
            .alert("沒有找到訂閱", isPresented: $showsNothingFound) {
                Button("看訂閱項目") { managesSubscriptions = true }
                Button("好", role: .cancel) {}
            } message: {
                Text(
                    "這個 Apple 帳號底下沒有芋音 Plus。"
                        + "如果當初是用別的 Apple 帳號訂的，換成那個帳號再按一次。"
                )
            }
            .manageSubscriptionsSheet(isPresented: $managesSubscriptions)
            .onChange(of: managesSubscriptions) { _, isShown in
                // 他可能剛取消或換方案，回來那一刻就要對。
                if !isShown {
                    Task { await PlusStore.shared.refreshAll() }
                }
            }
    }
}
