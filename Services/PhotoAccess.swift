@preconcurrency import Photos
import Foundation
import AVFoundation
import UIKit

enum PhotoAccess {
    static func authorized(_ status: PHAuthorizationStatus) -> Bool {
        status == .authorized || status == .limited
    }
    static func asset(_ id: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }
    static func availableIDs(_ ids: Set<String>) -> Set<String> {
        let results = PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
        return Set((0..<results.count).map { results.object(at: $0).localIdentifier })
    }
    static func thumbnail(_ id: String, size: CGSize) async -> UIImage? {
        guard let asset = asset(id) else { return nil }
        return await image(asset, size: size)
    }
    static func image(_ asset: PHAsset, size: CGSize) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            _ = PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { image, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                continuation.resume(returning: image)
            }
        }
    }
    static func video(_ id: String) async -> AVPlayerItem? {
        guard let asset = asset(id) else { return nil }
        return await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .automatic
            _ = PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }
    // PhotoKit exposes no public fileSize property. Stream resource bytes without downloading
    // remote-only assets or using undocumented KVC. Nil means the size is unknown.
    static func localBytes(_ asset: PHAsset) async -> Int64? {
        let resources = PHAssetResource.assetResources(for: asset)
        guard !resources.isEmpty else { return nil }
        var total: Int64 = 0
        for resource in resources {
            if Task.isCancelled { return nil }
            guard let count = await bytes(resource) else { return nil }
            total += count
        }
        return total
    }
    private final class ByteCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Int64 = 0
        func add(_ count: Int) { lock.lock(); value += Int64(count); lock.unlock() }
        func read() -> Int64 { lock.lock(); defer { lock.unlock() }; return value }
    }
    private final class ResourceCancellation: @unchecked Sendable {
        private let lock = NSLock()
        private var id: PHAssetResourceDataRequestID?
        private var cancelled = false
        func install(_ requestID: PHAssetResourceDataRequestID) {
            lock.lock()
            id = requestID
            let stop = cancelled
            lock.unlock()
            if stop { PHAssetResourceManager.default().cancelDataRequest(requestID) }
        }
        func cancel() {
            lock.lock()
            cancelled = true
            let requestID = id
            lock.unlock()
            if let requestID { PHAssetResourceManager.default().cancelDataRequest(requestID) }
        }
    }
    private static func bytes(_ resource: PHAssetResource) async -> Int64? {
        let cancellation = ResourceCancellation()
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = false
                let counter = ByteCounter()
                let id = PHAssetResourceManager.default().requestData(for: resource, options: options,
                    dataReceivedHandler: { counter.add($0.count) },
                    completionHandler: { error in continuation.resume(returning: error == nil ? counter.read() : nil) })
                cancellation.install(id)
            }
        }, onCancel: { cancellation.cancel() })
    }
    @MainActor
    static func delete(_ ids: Set<String>) async throws {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
        guard assets.count == ids.count, assets.count > 0 else { throw CleanupError.libraryChanged }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets)
        }
    }
}
enum CleanupError: LocalizedError {
    case libraryChanged
    var errorDescription: String? { String(localized: "Your library changed. Review the current selection and try again.") }
}
