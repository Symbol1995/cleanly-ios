import Foundation
import Combine

enum StorageService {
    static func snapshot() -> StorageSnapshot {
        do {
            let url = URL(fileURLWithPath: NSHomeDirectory())
            let values = try url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
            let total = Int64(values.volumeTotalCapacity ?? 0)
            let free = max(0, min(total, Int64(values.volumeAvailableCapacity ?? 0)))
            return StorageSnapshot(total: total, free: free)
        } catch { return .empty }
    }
}
@MainActor
final class CleanupLedger: ObservableObject {
    static let dailyLimit = 20
    private let defaults: UserDefaults
    private let key = "cleanly.cleanup.v1"
    private struct Record: Codable {
        var day = ""
        var today = 0
        var lifetimeCount = 0
        var lifetimeBytes: Int64 = 0
    }
    @Published private var record = Record()
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(Record.self, from: data) {
            record = saved
        }
        rollover()
    }
    private func dayKey(_ now: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: now)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
    func rollover(now: Date = .now) {
        let today = dayKey(now)
        guard record.day != today else { return }
        record.day = today
        record.today = 0
        save()
    }
    var remaining: Int { max(0, Self.dailyLimit - record.today) }
    var lifetimeCount: Int { record.lifetimeCount }
    var lifetimeBytes: Int64 { record.lifetimeBytes }
    func recordDeletion(_ receipt: DeletionReceipt, freeTier: Bool) {
        rollover()
        if freeTier { record.today += receipt.count }
        record.lifetimeCount += receipt.count
        record.lifetimeBytes += receipt.estimatedBytes
        save()
    }
    private func save() {
        if let data = try? JSONEncoder().encode(record) { defaults.set(data, forKey: key) }
    }
}
