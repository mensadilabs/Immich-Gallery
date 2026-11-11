import Combine
import Foundation
import StoreKit

@MainActor
final class SlideshowPurchaseManager: ObservableObject {
    static let shared = SlideshowPurchaseManager()
    static let productID = "com.mensadi.immich_gallery.slideshow_pack"

    @Published private(set) var product: Product?
    @Published private(set) var hasSlideshowPack = false
    @Published private(set) var isLoading = false
    @Published private(set) var isPurchasing = false
    @Published var errorMessage: String?

    private var transactionUpdatesTask: Task<Void, Never>?
    private let transactionGate = TransactionProcessingGate()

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
                _ = try Self.verified(result)
                await process(result)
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
        // All delivery paths wait for the same in-flight work for this ID.
        let key = TransactionDeliveryKey(id: transaction.id, revocationDate: transaction.revocationDate)
        await transactionGate.run(key: key) {
            // Refresh access before acknowledging delivery. Unverified or
            // unrelated purchases are never finished by this manager.
            await self.refreshEntitlements()
            await transaction.finish()
        }
    }

    private static func verified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value): return value
        case .unverified: throw StorePurchaseError.unverifiedTransaction
        }
    }
}

/// Coalesces simultaneous deliveries without suppressing later legitimate updates
/// (for example, a revocation for an already-finished transaction).
struct TransactionDeliveryKey: Hashable {
    let id: UInt64
    let revocationDate: Date?
}

@MainActor
final class TransactionProcessingGate {
    private var inFlight: [TransactionDeliveryKey: Task<Void, Never>] = [:]

    func run(key: TransactionDeliveryKey, operation: @escaping @MainActor () async -> Void) async {
        if let existing = inFlight[key] {
            await existing.value
            return
        }
        let task = Task { await operation() }
        inFlight[key] = task
        await task.value
        inFlight[key] = nil
    }
}

private enum StorePurchaseError: LocalizedError {
    case unverifiedTransaction

    var errorDescription: String? {
        "The App Store could not verify this purchase. Please try again."
    }
}
