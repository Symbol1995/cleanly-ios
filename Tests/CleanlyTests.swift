import XCTest
@testable import Cleanly

final class CleanlyTests: XCTestCase {
    private func item(_ id: String, _ bytes: Int64?, screenshot: Bool = false, video: Bool = false, sharpness: Double? = nil) -> MediaItem {
        MediaItem(id: id, date: .now, bytes: bytes, duration: 0, isVideo: video, screenshot: screenshot,
                  favorite: false, pixelCount: 100, sharpness: sharpness)
    }
    func testSharpnessSeparatesUniformAndSharpEdges() {
        let flat = [UInt8](repeating: 128, count: 64)
        let sharp: [UInt8] = (0..<64).map { index in
            let checker = ((index / 8) + (index % 8)) % 2
            return checker == 1 ? 255 : 0
        }
        XCTAssertEqual(PhotoScanner.laplacianVariance(flat, width: 8, height: 8), 0)
        XCTAssertGreaterThan(PhotoScanner.laplacianVariance(sharp, width: 8, height: 8), 65)
        XCTAssertEqual(PhotoScanner.laplacianVariance([], width: 8, height: 8), 0)
    }
    func testReclaimableDeduplicatesAcrossCategories() {
        let a = item("a", 100, sharpness: 400)
        let b = item("b", 200, sharpness: 20)
        let c = item("c", 300, screenshot: true)
        let r = ScanResult(items: [a,b,c], similar: [SimilarGroup(keep: a, alternatives: [b])])
        XCTAssertEqual(r.reclaimable, 500)
        XCTAssertEqual(r.recommended, ["b","c"])
    }
    func testGroupRemovalReassignsKeep() {
        let a = item("a", 1), b = item("b", 2), c = item("c", nil)
        var r = ScanResult(items: [a,b,c], similar: [SimilarGroup(keep: a, alternatives: [b,c])])
        r.remove(["a"])
        XCTAssertEqual(r.similar.first?.keep.id, "b")
        r.remove(["b"])
        XCTAssertTrue(r.similar.isEmpty)
    }
    func testLargeVideosAndUnknownSizes() {
        let a = item("a", nil, video: true), b = item("b", 100_000_000, video: true)
        let c = item("c", 40_000, video: true)
        let r = ScanResult(items: [a,b,c])
        XCTAssertEqual(r.videos.map(\.id), ["b","c","a"])
        XCTAssertEqual(r.reclaimable, 100_000_000)
    }
    @MainActor
    func testLedgerChargesOnlyFreeConfirmedDeletion() {
        let suite = "CleanlyTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let ledger = CleanupLedger(defaults: defaults)
        XCTAssertEqual(ledger.remaining, 20)
        ledger.recordDeletion(DeletionReceipt(count: 3, estimatedBytes: 1200, unknownCount: 0), freeTier: true)
        XCTAssertEqual(ledger.remaining, 17)
        ledger.recordDeletion(DeletionReceipt(count: 50, estimatedBytes: 2500, unknownCount: 1), freeTier: false)
        XCTAssertEqual(ledger.remaining, 17)
        XCTAssertEqual(ledger.lifetimeCount, 53)
        XCTAssertEqual(ledger.lifetimeBytes, 3700)
        let restored = CleanupLedger(defaults: defaults)
        XCTAssertEqual(restored.remaining, 17)
        XCTAssertEqual(restored.lifetimeBytes, 3700)
        restored.rollover(now: Calendar.current.date(byAdding: .day, value: 1, to: .now)!)
        XCTAssertEqual(restored.remaining, 20)
        XCTAssertEqual(restored.lifetimeCount, 53)
    }
}
