import Foundation
import StoreKit

/// 向 App Store 問事情的那幾支。只認 Apple 簽章驗得過的，驗不過的當沒有。
enum PlusReading {
    struct ShelfItem {
        let product: Product
        let offer: PlusOffer
    }

    struct Entitlement {
        let subscription: PlusSubscription?
        /// 剛買的那筆（或它的續訂）已經在 Apple 的清單裡。
        let listsRecent: Bool
    }

    /// 現在有效的訂閱。`recent` 是剛買的那筆：Apple 的清單偶爾慢一步，不能因此把剛付錢的人當沒買。
    static func entitlement(
        recent: VerificationResult<Transaction>?,
        now: Date = Date()
    ) async -> Entitlement {
        var candidates: [PlusSubscription] = []
        for await result in Transaction.currentEntitlements {
            if let entitled = subscription(from: result) {
                candidates.append(entitled)
            }
        }
        let bought = recent.flatMap { subscription(from: $0) }
        // 到期日也要比：剛換成年繳時，清單上可能還是同一份訂閱的舊月繳。
        let listsRecent = candidates.contains { listed in
            guard let bought else {
                return false
            }
            return listed.originalID == bought.originalID && listed.expiresAt >= bought.expiresAt
        }
        if let bought, !listsRecent, bought.expiresAt > now {
            candidates.append(bought)
        }
        return Entitlement(
            subscription: candidates.max { $0.expiresAt < $1.expiresAt },
            listsRecent: listsRecent
        )
    }

    static func subscription(from result: VerificationResult<Transaction>) -> PlusSubscription? {
        guard case let .verified(transaction) = result,
              let plan = PlusPlan(productID: transaction.productID),
              let expiresAt = transaction.expirationDate, transaction.revocationDate == nil,
              !transaction.isUpgraded
        else {
            return nil
        }
        return PlusSubscription(
            transactionID: transaction.id,
            originalID: transaction.originalID,
            plan: plan,
            expiresAt: expiresAt,
            isTrial: transaction.offer?.paymentMode == .freeTrial,
            jws: result.jwsRepresentation,
            groupID: transaction.subscriptionGroupID
        )
    }

    /// 問不到、驗不過都回 nil，由 `PlusSubscription.phase` 當成會續訂。
    static func renewal(for current: PlusSubscription) async -> PlusSubscription.Renewal? {
        guard let groupID = current.groupID,
              let statuses = try? await Product.SubscriptionInfo.status(for: groupID)
        else {
            return nil
        }
        for status in statuses {
            guard case let .verified(transaction) = status.transaction,
                  transaction.originalID == current.originalID,
                  case let .verified(info) = status.renewalInfo
            else {
                continue
            }
            return PlusSubscription.Renewal(
                willAutoRenew: info.willAutoRenew,
                nextPlan: info.autoRenewPreference.flatMap { PlusPlan(productID: $0) },
                graceUntil: info.gracePeriodExpirationDate,
                price: info.renewalPrice,
                currencyCode: info.currency?.identifier
            )
        }
        return nil
    }

    /// 請 Apple 重新同步這個帳號買過的，會跳登入。同步好了回 nil。
    static func syncProblem() async -> PlusStore.RestoreOutcome? {
        do {
            try await AppStore.sync()
            return nil
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            return .offline
        }
    }

    /// 兩個方案都要讀到才算：少一個，「先選月繳或年繳」就是假的。
    static func shelf() async -> [ShelfItem]? {
        let plans = PlusPlan.allCases
        guard let products = try? await Product.products(for: plans.map(\.productID)) else {
            return nil
        }
        var items: [ShelfItem] = []
        for plan in plans {
            guard let product = products.first(where: { $0.id == plan.productID }),
                  let current = await offer(for: product)
            else {
                return nil
            }
            items.append(ShelfItem(product: product, offer: current))
        }
        return items
    }

    static func offer(for product: Product) async -> PlusOffer? {
        guard let plan = PlusPlan(productID: product.id),
              let info = product.subscription,
              let period = PlusPeriod(info.subscriptionPeriod)
        else {
            return nil
        }
        let freeTrial = await trial(in: info)
        return PlusOffer(
            plan: plan,
            price: product.price,
            displayPrice: product.displayPrice,
            period: period,
            perMonthText: plan == .yearly ? perMonthText(for: product) : nil,
            trial: freeTrial,
            priceFormat: product.priceFormatStyle
        )
    }

    private static func trial(in info: Product.SubscriptionInfo) async -> PlusPeriod? {
        guard let intro = info.introductoryOffer, intro.paymentMode == .freeTrial,
              await info.isEligibleForIntroOffer
        else {
            return nil
        }
        return PlusPeriod(intro.period, count: intro.periodCount)
    }

    private static func perMonthText(for product: Product) -> String {
        let amount = PlusPricing.perMonth(yearly: product.price)
        let style = product.priceFormatStyle
        return PlusPricing.hidesFraction(yearly: product.price)
            ? amount.formatted(style.precision(.fractionLength(0)))
            : amount.formatted(style)
    }
}
