import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import Immich_Gallery

/// StoreKit's test session is process-wide; these scenarios must not overlap.
@MainActor
@Suite(.serialized)
struct SlideshowPurchaseStoreKitTests {
    private func withSession(_ body: (SKTestSession) async throws -> Void) async throws {
        let configuration = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Immich Gallery.storekit")
        let session = try SKTestSession(contentsOf: configuration)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }
        try await body(session)
    }

    private func waitUntil(
        timeout: Duration = .seconds(10),
        _ condition: () async -> Bool
    ) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while clock.now < deadline {
            if await condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return await condition()
    }

    @Test func purchaseUnlocksAndRestoresAfterRelaunch() async throws {
        try await withSession { _ in
            let manager = SlideshowPurchaseManager(startAutomatically: false)
            await manager.loadProduct()
            try #require(manager.product?.id == SlideshowPurchaseManager.productID)
            #expect(await manager.purchaseSlideshowPack())
            #expect(manager.hasSlideshowPack)

            // Purchasing must finish delivery, not leave a transaction that
            // will be redelivered indefinitely.
            let unfinished = await Transaction.unfinished.contains {
                guard case .verified(let transaction) = $0 else { return false }
                return transaction.productID == SlideshowPurchaseManager.productID
            }
            #expect(!unfinished)

            let relaunched = SlideshowPurchaseManager(startAutomatically: false)
            await relaunched.refreshEntitlements()
            #expect(relaunched.hasSlideshowPack)
            await relaunched.restorePurchases()
            #expect(relaunched.hasSlideshowPack)
            #expect(relaunched.statusMessage == nil)
            #expect(relaunched.errorMessage == nil)
        }
    }

    @Test func restoreReportsNoPurchaseAndStoreFailure() async throws {
        try await withSession { session in
            let manager = SlideshowPurchaseManager(startAutomatically: false)
            await manager.restorePurchases()
            #expect(!manager.hasSlideshowPack)
            #expect(manager.statusMessage?.contains("No Immich Gallery+ purchase") == true)
            #expect(manager.errorMessage == nil)

            try await session.setSimulatedError(.generic(.systemError(NSError(domain: "Test", code: 1))), forAPI: .appStoreSync)
            await manager.restorePurchases()
            #expect(!manager.hasSlideshowPack)
            #expect(manager.errorMessage != nil)
            #expect(manager.statusMessage == nil)
            #expect(!manager.isRestoring)
        }
    }

    @Test func unfinishedPurchaseIsRecoveredAndFinished() async throws {
        try await withSession { session in
            let transaction = try await session.buyProduct(identifier: SlideshowPurchaseManager.productID)
            let beforeRecovery = await Transaction.unfinished.contains {
                guard case .verified(let item) = $0 else { return false }
                return item.id == transaction.id
            }
            try #require(beforeRecovery)

            let manager = SlideshowPurchaseManager(startAutomatically: false)
            await manager.recoverUnfinishedTransactions()
            #expect(manager.hasSlideshowPack)
            let afterRecovery = await Transaction.unfinished.contains {
                guard case .verified(let item) = $0 else { return false }
                return item.id == transaction.id
            }
            #expect(!afterRecovery)
        }
    }

    @Test func productLoadFailureCanBeRetried() async throws {
        try await withSession { session in
            let manager = SlideshowPurchaseManager(startAutomatically: false)
            try await session.setSimulatedError(.generic(.systemError(NSError(domain: "Test", code: 1))), forAPI: .loadProducts)
            await manager.loadProduct()
            #expect(manager.product == nil)
            #expect(manager.errorMessage != nil)
            #expect(!manager.isLoading)

            try await session.setSimulatedError(nil, forAPI: .loadProducts)
            await manager.loadProduct()
            #expect(manager.product?.id == SlideshowPurchaseManager.productID)
            #expect(manager.errorMessage == nil)
        }
    }

    @Test func failedPurchaseDoesNotUnlock() async throws {
        try await withSession { session in
            let manager = SlideshowPurchaseManager(startAutomatically: false)
            await manager.loadProduct()
            try #require(manager.product != nil)
            try await session.setSimulatedError(.generic(.systemError(NSError(domain: "Test", code: 2))), forAPI: .purchase)
            #expect(!(await manager.purchaseSlideshowPack()))
            #expect(!manager.hasSlideshowPack)
            #expect(manager.errorMessage != nil)
            #expect(!manager.isPurchasing)
        }
    }

    @Test func externalPurchaseAndRefundUpdateLiveEntitlement() async throws {
        try await withSession { session in
            let manager = SlideshowPurchaseManager(startAutomatically: false)
            manager.startTransactionListener()
            // StoreKit does not expose listener-registration readiness; allow
            // its update stream to subscribe before external delivery.
            try await Task.sleep(for: .milliseconds(200))
            let transaction = try await session.buyProduct(identifier: SlideshowPurchaseManager.productID)
            let delivered = try await waitUntil { manager.hasSlideshowPack }
            try #require(delivered)
            try session.refundTransaction(identifier: UInt(transaction.id))
            let revoked = try await waitUntil { !manager.hasSlideshowPack }
            #expect(revoked)
        }
    }

    @Test func askToBuyUnlocksOnlyAfterApproval() async throws {
        try await withSession { session in
            session.askToBuyEnabled = true
            let manager = SlideshowPurchaseManager(startAutomatically: false)
            manager.startTransactionListener()
            await manager.loadProduct()
            try #require(manager.product != nil)
            #expect(!(await manager.purchaseSlideshowPack()))
            #expect(!manager.hasSlideshowPack)
            #expect(manager.errorMessage?.contains("pending") == true)
            let transaction = try #require(session.allTransactions().first)
            try session.approveAskToBuyTransaction(identifier: transaction.identifier)
            let unlocked = try await waitUntil { manager.hasSlideshowPack }
            #expect(unlocked)
            #expect(manager.errorMessage == nil)
        }
    }
}
