import Foundation
import Observation
import StoreKit

/// 芋音 Plus 的訂閱：買了沒、方案與價格、伺服器上的點數。整個 App 共用一份。
/// 買了沒不存在手機上，每次問 Apple；問過的先維持原樣，問不到不改。
/// 真正給不給用由伺服器驗 `jws` 決定，這裡只管畫面。
@MainActor
@Observable
final class PlusStore {
    static let shared = PlusStore()

    /// AI 請求走哪條路。畫面看這個，不直接看 `AIRoute.stored()`：設定裡換了才會馬上跟著變。
    private(set) var route = AIRoute.stored()
    private(set) var subscription: PlusSubscription?
    /// 上次讀到的。
    private(set) var status: ServerStatus?
    /// 最近一次有沒有讀到；沒讀到時畫面寫「連上網路後更新」，不拿舊數字充數。
    private(set) var isStatusCurrent = false
    /// 空的就是還沒讀到價格。
    private(set) var offers: [PlusOffer] = []
    private(set) var isBusy = false
    /// 剛開始試用，付費頁收掉之後要問一次通知權限。
    var asksAboutReminder = false

    /// Apple 回答過有沒有訂閱沒。沒回答過就不能當成沒訂，排好的到期通知不能因此刪掉。
    @ObservationIgnored private(set) var hasAnswer = false
    @ObservationIgnored private var products: [PlusPlan: Product] = [:]
    @ObservationIgnored private var recentPurchase: VerificationResult<Transaction>?
    /// 買成功、退款直接改過幾次。問到一半被改過，那次問的結果就不算。
    @ObservationIgnored private var directChanges = 0
    @ObservationIgnored private var statusRequests = 0
    @ObservationIgnored private var transactionUpdates: Task<Void, Never>?
    @ObservationIgnored private var renewalUpdates: Task<Void, Never>?
    @ObservationIgnored private var firstRefresh: Task<Void, Never>?
    @ObservationIgnored private var offerLoading: Task<Void, Never>?

    /// 現在有效那筆訂閱的憑證，每次請求帶給伺服器驗。
    var jws: String? {
        subscription?.jws
    }

    private init() {
        startListening()
    }

    /// 走自己金鑰的測試版不問 Apple，跟以前一樣；設定換到芋音伺服器那一刻才開始。
    private func startListening() {
        guard route == .server, transactionUpdates == nil else {
            return
        }
        transactionUpdates = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.receive(result)
            }
        }
        // 取消續訂、扣款失敗、到期不會有新交易，只從這裡來。
        renewalUpdates = Task { [weak self] in
            for await _ in Product.SubscriptionInfo.Status.updates {
                guard await self?.refresh() == true else { continue }
                await self?.refreshDetails()
            }
        }
        firstRefresh = Task { [weak self] in
            _ = await self?.refresh()
        }
    }

    /// 等打開 App 那一次問完（最多 10 秒），買過的人才不會被當成沒買。
    func ready() async {
        await firstRefresh?.value
    }

    /// 重問 Apple 現在有沒有訂閱，不會跳登入。10 秒沒問完回 false，維持原樣。
    @discardableResult
    func refresh() async -> Bool {
        let changesBefore = directChanges
        let recent = recentPurchase
        let answer = await PlusTimeLimit.answer {
            await PlusReading.entitlement(recent: recent)
        }
        guard let answer else {
            return false
        }
        hasAnswer = true
        if changesBefore == directChanges {
            apply(answer.subscription)
            if answer.listsRecent {
                // 之後只看 Apple 的清單：換了 Apple 帳號，前一個帳號買的才不會一直算在這裡。
                recentPurchase = nil
            }
        }
        return true
    }

    /// 每次打開芋音、從「管理訂閱」回來都叫：訂閱、會不會續訂、提醒、點數全部對一次。
    func refreshAll() async {
        guard route == .server else {
            return
        }
        if await refresh() {
            await refreshDetails()
        }
        await refreshStatus()
    }

    /// 沒讀到時上次的還留著；同時問好幾次時只收最後那次的。
    func refreshStatus() async {
        guard route == .server else {
            return
        }
        statusRequests += 1
        let request = statusRequests
        await ready()
        let answer = try? await YuyinServer.shared.status()
        guard request == statusRequests else {
            return
        }
        isStatusCurrent = answer != nil
        if let answer {
            status = answer
        }
    }

    /// 讀價格與試用資格，最多等 10 秒。讀不到就清空：不放上次的價格。
    func loadOffers() async {
        if let offerLoading {
            await offerLoading.value
            return
        }
        let loading = Task {
            let answer = await PlusTimeLimit.answer { await PlusReading.shelf() }
            let items = answer.flatMap(\.self) ?? []
            products = Dictionary(uniqueKeysWithValues: items.map { ($0.offer.plan, $0.product) })
            offers = items.map(\.offer)
        }
        offerLoading = loading
        await loading.value
        offerLoading = nil
    }

    /// 測試版在設定裡換路。先把另一條路上的同意收掉再換，換的瞬間才不會有字照舊的同意送出去。
    func setRoute(_ newRoute: AIRoute) {
        guard newRoute != route else {
            return
        }
        AIConsentRoute.dropOutdatedConsent(for: newRoute)
        newRoute.store()
        route = newRoute
        startListening()
        Task { await refreshAll() }
    }
}

/// 交易進來之後。
extension PlusStore {
    /// 續訂、家人同意、別支手機買的、退款都從這裡進來。
    /// 先記成有訂閱才 `finish()`；這次沒記成就不 finish，下次打開 Apple 會再送一次。
    private func receive(_ result: VerificationResult<Transaction>) async {
        guard case let .verified(transaction) = result,
              PlusPlan(productID: transaction.productID) != nil
        else {
            return
        }
        if transaction.revocationDate != nil {
            revoke(transactionID: transaction.id)
        } else {
            recentPurchase = result
            directChanges += 1
        }
        guard await refresh() else {
            return
        }
        await transaction.finish()
        await refreshDetails()
        await refreshStatus()
    }

    private func revoke(transactionID: UInt64) {
        directChanges += 1
        if case let .verified(recent) = recentPurchase, recent.id == transactionID {
            recentPurchase = nil
        }
        if subscription?.transactionID == transactionID {
            subscription = nil
        }
    }

    /// 同一筆交易重問時，先留著上次知道的續訂狀態，等 `refreshDetails` 換掉。
    private func apply(_ answer: PlusSubscription?) {
        var updated = answer
        if updated?.transactionID == subscription?.transactionID {
            updated?.renewal = subscription?.renewal
        }
        subscription = updated
    }

    /// 會不會續訂、價格、到期提醒。跟 `refresh` 分開：伺服器要憑證時不用等這些。
    private func refreshDetails() async {
        if let current = subscription {
            let answer = await PlusTimeLimit.answer { await PlusReading.renewal(for: current) }
            // 問不到就留著上次知道的：斷線時不能把「已取消」講成「會扣款」。
            if let renewal = answer.flatMap(\.self),
               subscription?.transactionID == current.transactionID
            {
                subscription?.renewal = renewal
            }
        }
        if offers.isEmpty, subscription != nil {
            await loadOffers()
        }
        await TrialReminder().reconcile(with: self)
    }
}

/// 買、恢復。
extension PlusStore {
    /// `purchase` 是畫面給的 Apple 付款動作，確認框才會出現在那個畫面上。
    /// 付款確認框不設時限；付費頁中途收掉，這裡照樣做完。
    func buy(
        _ offer: PlusOffer,
        purchase: @MainActor (Product) async throws -> Product.PurchaseResult
    ) async -> PurchaseOutcome {
        guard !isBusy, subscription == nil, let product = products[offer.plan] else {
            return .cancelled
        }
        isBusy = true
        defer { isBusy = false }
        let answer = await PlusTimeLimit.answer { await PlusReading.offer(for: product) }
        guard let current = answer.flatMap(\.self) else {
            return .failed(isOffline: true)
        }
        guard current == offer else {
            await loadOffers()
            return .termsChanged
        }
        do {
            return try await settle(purchase(product))
        } catch {
            return PurchaseOutcome(error)
        }
    }

    /// 驗不過的不給用、也不 finish：錢可能已經收了，畫面會叫他按「恢復購買」。
    private func settle(_ result: Product.PurchaseResult) async -> PurchaseOutcome {
        switch result {
        case let .success(verification):
            guard case let .verified(transaction) = verification,
                  let bought = PlusReading.subscription(from: verification)
            else {
                return .failed(isOffline: false)
            }
            recentPurchase = verification
            directChanges += 1
            hasAnswer = true
            subscription = bought
            asksAboutReminder = bought.isTrial
            await transaction.finish()
            refreshAfterChange()
            return .bought
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .failed(isOffline: false)
        }
    }

    /// 先看手機上已經有的，沒有才 `AppStore.sync()`：那支會跳 Apple 帳號登入，只能在使用者按了之後叫。
    func restore() async -> RestoreOutcome {
        guard !isBusy else {
            return .cancelled
        }
        isBusy = true
        defer { isBusy = false }
        await refresh()
        if subscription == nil {
            if let problem = await PlusReading.syncProblem() {
                return problem
            }
            guard await refresh() else {
                return .offline
            }
        }
        guard subscription != nil else {
            return .nothing
        }
        refreshAfterChange()
        return .found
    }

    /// 不讓付費頁等這些：權益已經記好了，點數和提醒慢一點沒關係。
    private func refreshAfterChange() {
        Task {
            await refreshDetails()
            await refreshStatus()
        }
    }
}
