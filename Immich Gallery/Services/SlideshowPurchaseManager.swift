import Combine
import Foundation
import StoreKit

@MainActor
final class SlideshowPurchaseManager: ObservableObject {
    static let shared = SlideshowPurchaseManager()
    static let productID = "com.mensadi.immich-gallery.slideshow-pack"

    @Published private(set) var product: Product?
    @Published private(set) var hasSlideshowPack = false
    @Published private(set) var isLoading = false
    @Published private(set) var isPurchasing = false
    @Published var errorMessage: String?

    private var transactionUpdatesTask: Task<Void, Never>?

    private init() {
        transactionUpdatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                guard let self else { return }
                await self.process(update)
            }
        }

        Task {
            // Updates cover new transactions; unfinished also recovers purchases
            // delivered before this listener started or interrupted at shutdown.
            await recoverUnfinishedTransactions()
            await refreshEntitlements()
            await loadProduct()
        }
    }

    deinit {
        transactionUpdatesTask?.cancel()
    }

    func loadProduct() async {
        guard product == nil else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            product = try await Product.products(for: [Self.productID]).first
            if product == nil {
                errorMessage = "Purchase item unavailable. Check the StoreKit test configuration or App Store Connect product."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshEntitlements() async {
        var isUnlocked = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                isUnlocked = true
            }
        }
        hasSlideshowPack = isUnlocked
    }

    func purchaseSlideshowPack() async -> Bool {
        guard let product else {
            await loadProduct()
            return false
        }

        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }

        do {
            switch try await product.purchase() {
            case .success(let result):
                let transaction = try Self.verified(result)
                await transaction.finish()
                await refreshEntitlements()
                return hasSlideshowPack
            case .pending:
                errorMessage = "Purchase pending approval. The pack will unlock when the purchase completes."
                return false
            case .userCancelled:
                return false
            @unknown default:
                return false
            }
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func restorePurchases() async {
        errorMessage = nil
        do {
            try await AppStore.sync()
            await refreshEntitlements()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func recoverUnfinishedTransactions() async {
        for await result in Transaction.unfinished {
            await process(result)
        }
    }

    private func process(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result,
              transaction.productID == Self.productID else { return }
        // Grant or revoke access based on verified current entitlements before
        // acknowledging delivery. Unverified or unrelated purchases are untouched.
        await refreshEntitlements()
        await transaction.finish()
    }

    private static func verified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value): return value
        case .unverified: throw StorePurchaseError.unverifiedTransaction
        }
    }
}

private enum StorePurchaseError: LocalizedError {
    case unverifiedTransaction

    var errorDescription: String? {
        "The App Store could not verify this purchase. Please try again."
    }
}
