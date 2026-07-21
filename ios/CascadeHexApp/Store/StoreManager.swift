import StoreKit
import Observation

/// StoreKit 2 wrapper for the single non-consumable unlock.
/// Unlock buys: unlimited games, local pass-and-play (2–4 human seats),
/// and online multiplayer.
@MainActor @Observable
final class StoreManager {
    static let unlockID = "com.ianrichardson.cascadehex.unlock"

    private(set) var isUnlocked = false
    private(set) var unlockProduct: Product?
    private(set) var purchaseError: String?
    private var updatesTask: Task<Void, Never>?

    init() {
        // resolve current entitlement immediately, then keep listening
        updatesTask = Task { [weak self] in
            await self?.refreshEntitlement()
            guard let self else { return }
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    if transaction.productID == Self.unlockID && transaction.revocationDate == nil {
                        self.isUnlocked = true
                    }
                    await transaction.finish()
                }
                await self.refreshEntitlement()
            }
        }
    }

    func loadProducts() async {
        do {
            let products = try await Product.products(for: [Self.unlockID])
            unlockProduct = products.first
        } catch {
            purchaseError = "Couldn't load the unlock from the App Store. Check your connection and try again."
        }
    }

    func refreshEntitlement() async {
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == Self.unlockID,
               transaction.revocationDate == nil {
                isUnlocked = true
                return
            }
        }
    }

    /// Returns true when the purchase completed and the unlock is active.
    @discardableResult
    func purchaseUnlock() async -> Bool {
        purchaseError = nil
        guard let product = unlockProduct else {
            await loadProducts()
            guard unlockProduct != nil else { return false }
            return await purchaseUnlock()
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    isUnlocked = true
                    await transaction.finish()
                    return true
                }
                purchaseError = "The App Store couldn't verify the purchase."
                return false
            case .userCancelled, .pending:
                return false
            @unknown default:
                return false
            }
        } catch {
            purchaseError = "Purchase failed: \(error.localizedDescription)"
            return false
        }
    }

    /// App Review requires an explicit restore control.
    func restorePurchases() async {
        purchaseError = nil
        do {
            try await AppStore.sync()
            await refreshEntitlement()
            if !isUnlocked { purchaseError = "No previous purchase found for this Apple ID." }
        } catch {
            purchaseError = "Restore failed: \(error.localizedDescription)"
        }
    }
}
