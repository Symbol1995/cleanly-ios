import SwiftUI
@preconcurrency import Photos

@MainActor
final class CleanlyModel: ObservableObject {
    @Published private(set) var authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var result = ScanResult()
    @Published private(set) var scanned = false
    @Published private(set) var scanning = false
    @Published private(set) var progress = 0.0
    @Published private(set) var storage = StorageSnapshot.empty
    @Published private(set) var staged: Set<String> = []
    @Published private(set) var deleting = false
    @Published var receipt: DeletionReceipt?
    @Published var message: String?
    let ledger = CleanupLedger()
    private let scanner = PhotoScanner()
    private var scanTask: Task<Void, Never>?
    var authorized: Bool { PhotoAccess.authorized(authorization) }
    var selected: [MediaItem] { result.items.filter { staged.contains($0.id) } }
    var stagedBytes: Int64 { selected.compactMap(\.bytes).reduce(0,+) }
    var lowStorage: Bool { storage.total > 0 && storage.free < 1_000_000_000 }
    func refresh() {
        let old = authorization
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        storage = StorageService.snapshot()
        ledger.rollover()
        if !authorized {
            cancelScan()
            result = ScanResult()
            staged = []
            scanned = false
        } else if old != authorization || scanned {
            reconcile()
        }
        objectWillChange.send()
    }
    func requestAccess() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        refresh()
    }
    func reconcile() {
        let available = PhotoAccess.availableIDs(Set(result.items.map(\.id)))
        let absent = Set(result.items.map(\.id)).subtracting(available)
        if !absent.isEmpty {
            result.remove(absent)
            staged.subtract(absent)
        }
    }
    func startScan() {
        guard authorized, !scanning, !deleting else { return }
        scanning = true; progress = 0
        scanTask = Task { [weak self] in
            guard let self else { return }
            defer { self.scanning = false; self.scanTask = nil }
            do {
                let found = try await scanner.scan { [weak self] value in
                    await self?.setProgress(value)
                }
                try Task.checkCancellation()
                guard self.authorized else { return }
                self.result = found
                self.scanned = true
                self.staged.formIntersection(Set(found.items.map(\.id)))
                self.reconcile()
                self.storage = StorageService.snapshot()
            } catch is CancellationError {} catch {
                self.message = String(localized: "Scan interrupted. Please try again.")
            }
        }
    }
    private func setProgress(_ value: Double) { progress = value }
    func cancelScan() { scanTask?.cancel() }
    func stage(_ ids: Set<String>) {
        guard !deleting else { return }
        staged.formUnion(ids.intersection(Set(result.items.map(\.id))))
    }
    func unstage(_ ids: Set<String>) { guard !deleting else { return }; staged.subtract(ids) }
    func toggle(_ id: String) {
        if staged.contains(id) { unstage([id]) } else { stage([id]) }
    }
    func clear() { guard !deleting else { return }; staged.removeAll() }
    func deleteReviewed(ids: Set<String>, purchase: PurchaseService) async {
        guard authorized, !deleting, !scanning, !ids.isEmpty else { return }
        deleting = true; defer { deleting = false; objectWillChange.send() }
        // Re-evaluate the entitlement and the day's allowance immediately before deletion.
        await purchase.refreshEntitlements()
        ledger.rollover()
        let freeTier = !purchase.isPro
        let actual = selected.filter { ids.contains($0.id) }
        guard actual.count == ids.count, !freeTier || actual.count <= ledger.remaining else {
            message = String(localized: "Daily limit reached. Reduce the selection or upgrade to Pro.")
            return
        }
        do {
            try await PhotoAccess.delete(ids)
            let report = DeletionReceipt(count: actual.count, estimatedBytes: actual.compactMap(\.bytes).reduce(0,+),
                                         unknownCount: actual.filter { $0.bytes == nil }.count)
            ledger.recordDeletion(report, freeTier: freeTier)
            staged.subtract(ids)
            result.remove(ids)
            storage = StorageService.snapshot()
            receipt = report
        } catch {
            // Cancellation or denied native confirmation never consumes the daily allowance.
            reconcile()
            message = String(localized: "Deletion was not completed. Your remaining selection is safe.")
        }
    }
}

final class LibraryObserver: NSObject, PHPhotoLibraryChangeObserver {
    private let change: @MainActor () -> Void
    init(change: @escaping @MainActor () -> Void) {
        self.change = change
        super.init()
        PHPhotoLibrary.shared().register(self)
    }
    deinit { PHPhotoLibrary.shared().unregisterChangeObserver(self) }
    func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [change] in change() }
    }
}
