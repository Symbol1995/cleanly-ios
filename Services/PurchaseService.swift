import Foundation
import StoreKit
import Combine

@MainActor
final class PurchaseService: ObservableObject {
    static let yearly = "cleanly_pro_yearly"
    static let monthly = "cleanly_pro_monthly"
    static let ids = [yearly, monthly]
    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var ready = false
    @Published private(set) var busy = false
    @Published private(set) var yearlyTrialEligible = false
    @Published var message: String?
    private var listener: Task<Void, Never>?
    init() {
        listener = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self, !Task.isCancelled else { break }
                if case .verified(let transaction) = result, Self.ids.contains(transaction.productID) {
                    await self.refreshEntitlements()
                    await transaction.finish()
                }
            }
        }
    }
    deinit { listener?.cancel() }
    func start() async {
        await refreshEntitlements()
        await load()
    }
    func refreshEntitlements() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Self.ids.contains(t.productID),
               t.revocationDate == nil, !t.isUpgraded { active = true }
        }
        isPro = active
        ready = true
    }
    func load() async {
        do {
            products = try await Product.products(for: Self.ids).sorted {
                $0.id == Self.yearly && $1.id != Self.yearly
            }
            if let subscription = products.first(where: { $0.id == Self.yearly })?.subscription,
               let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial,
               offer.period.unit == .day && offer.period.value == 7 ||
               offer.period.unit == .week && offer.period.value == 1 {
                yearlyTrialEligible = await subscription.isEligibleForIntroOffer
            } else { yearlyTrialEligible = false }
        } catch { message = String(localized: "Plans could not be loaded. Please try again.") }
    }
    func purchase(_ product: Product) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else {
                    message = String(localized: "Purchase could not be verified."); return
                }
                await refreshEntitlements()
                await t.finish()
            case .pending: message = String(localized: "Purchase pending approval.")
            case .userCancelled: break
            @unknown default: message = String(localized: "Purchase could not be verified.")
            }
        } catch { message = String(localized: "Purchase could not be completed. Please try again.") }
    }
    func restore() async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            message = isPro ? String(localized: "Purchases restored.") : String(localized: "No active subscription found.")
        } catch { message = String(localized: "Restore failed. Please try again.") }
    }
}
