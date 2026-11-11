import Foundation
import Testing
@testable import Immich_Gallery

@MainActor
struct TransactionProcessingGateTests {
    @Test func coalescesConcurrentDeliveriesAndAllowsLaterUpdates() async throws {
        let gate = TransactionProcessingGate()
        let key = TransactionDeliveryKey(id: 123, revocationDate: nil)
        var calls = 0
        var resumeFirst: CheckedContinuation<Void, Never>?
        let first = Task {
            await gate.run(key: key) {
                calls += 1
                await withCheckedContinuation { resumeFirst = $0 }
            }
        }
        while resumeFirst == nil { await Task.yield() }

        var secondReturned = false
        let second = Task {
            await gate.run(key: key) { calls += 1 }
            secondReturned = true
        }
        // Let the second delivery join the in-flight operation.
        try await Task.sleep(for: .milliseconds(50))
        #expect(calls == 1)
        #expect(!secondReturned)
        resumeFirst?.resume()
        await first.value
        await second.value
        #expect(calls == 1)
        #expect(secondReturned)

        await gate.run(key: key) { calls += 1 }
        #expect(calls == 2)
    }

    @Test func doesNotCoalesceRevocationWithOriginalDelivery() async {
        let original = TransactionDeliveryKey(id: 123, revocationDate: nil)
        let revoked = TransactionDeliveryKey(id: 123, revocationDate: Date())
        #expect(original != revoked)
    }
}
