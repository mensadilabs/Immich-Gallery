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
    @Published private(set) var isRestoring = false
    @Published private(set) var statusMessage: String?
    @Published var errorMessage: String?

    private var transactionUpdatesTask: Task<Void, Never>?
    private let transactionGate = TransactionProcessingGate()
    private var entitlementRefreshVersion = 0
    private var entitlementRefreshTask: Task<Void, Never>?

    init(startAutomatically: Bool = true) {
        guard startAutomatically else { return }
        startTransactionListener()

        Task {
            // Updates cover new transactions; unfinished also recovers purchases
            // delivered before this listener started or interrupted at shutdown.
            await recoverUnfinishedTransactions()
            await refreshEntitlements()
            await loadProduct()
        }
    }

    func startTransactionListener() {
        guard transactionUpdatesTask == nil else { return }
        transactionUpdatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                guard let self else { return }
                await self.process(update)
            }
        }
    }

    deinit {
        transactionUpdatesTask?.cancel()
    }

    func loadProduct() async {
        guard product == nil, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        statusMessage = nil
        defer { isLoading = false }

        do {
            product = try await Product.products(for: [Self.productID]).first
            if product == nil {
                errorMessage = "Immich Gallery+ is currently unavailable. Please try again later."
            }
        } catch {
            errorMessage = "Unable to load Immich Gallery+. Please check your connection and try again."
        }
    }

    func refreshEntitlements() async {
        // A newer refresh supersedes an older snapshot. Wait for the newer
        // refresh before returning so purchase/restore callers see its result.
        entitlementRefreshVersion += 1
        let version = entitlementRefreshVersion
        let task = Task { @MainActor in
            var isUnlocked = false
            #if DEBUG
            print("[Gallery+ diagnostics] Refreshing current entitlements")
            #endif
            for await result in Transaction.currentEntitlements {
                guard case .verified(let transaction) = result else {
                    #if DEBUG
                    print("[Gallery+ diagnostics] Ignored an unverified entitlement")
                    #endif
                    continue
                }
                guard transaction.productID == Self.productID else { continue }
                #if DEBUG
                print("[Gallery+ diagnostics] Verified Plus entitlement: environment=\(transaction.environment), revoked=\(transaction.revocationDate != nil)")
                #endif
                if transaction.revocationDate == nil {
                    isUnlocked = true
                }
            }
            guard version == self.entitlementRefreshVersion else { return }
            #if DEBUG
            print("[Gallery+ diagnostics] Entitlement refresh complete: unlocked=\(isUnlocked)")
            #endif
            self.hasSlideshowPack = isUnlocked
            if isUnlocked {
                self.statusMessage = nil
                self.errorMessage = nil
            }
        }
        entitlementRefreshTask = task
        await task.value
        while version != entitlementRefreshVersion, let latest = entitlementRefreshTask {
            let observedVersion = entitlementRefreshVersion
            await latest.value
            if observedVersion == entitlementRefreshVersion { break }
        }
        if version == entitlementRefreshVersion { entitlementRefreshTask = nil }
    }

    func purchaseSlideshowPack() async -> Bool {
        guard !isPurchasing, !isRestoring else { return false }
        guard let product else {
            await loadProduct()
            return false
        }

        isPurchasing = true
        errorMessage = nil
        statusMessage = nil
        defer { isPurchasing = false }

        do {
            switch try await product.purchase() {
            case .success(let result):
                _ = try Self.verified(result)
                await process(result)
                if !hasSlideshowPack {
                    statusMessage = "Purchase completed. If the effects don't unlock, try Restore Purchases."
                }
                return hasSlideshowPack
            case .pending:
                errorMessage = "Purchase pending approval. The pack will unlock when the purchase completes."
                return false
            case .userCancelled:
                return false
            @unknown default:
                errorMessage = "The purchase could not be completed. Please try again."
                return false
            }
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func restorePurchases() async {
        guard !isRestoring, !isPurchasing else { return }
        isRestoring = true
        errorMessage = nil
        statusMessage = nil
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !hasSlideshowPack {
                statusMessage = "No Immich Gallery+ purchase found for this Apple Account."
            }
        } catch {
            errorMessage = "Unable to restore purchases. Please check your connection and try again."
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
