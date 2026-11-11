import Testing
import UIKit
@testable import Immich_Gallery

struct OriginalImageCacheTests {
    @Test func originalIsReusedFromMemory() async throws {
        let key = UUID().uuidString
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        var loads = 0
        let first = try await ThumbnailCache.shared.getOriginal(for: key) {
            loads += 1
            return image
        }
        let second = try await ThumbnailCache.shared.getOriginal(for: key) {
            loads += 1
            return image
        }
        #expect(first === image)
        #expect(second === image)
        #expect(loads == 1)
    }
}
