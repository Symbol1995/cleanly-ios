@preconcurrency import Photos
@preconcurrency import Vision
import CoreGraphics
import UIKit

actor PhotoScanner {
    private struct Feature {
        let item: MediaItem
        let observation: VNFeaturePrintObservation
        let hash: UInt64
    }
    // Revision 2 produces normalized embeddings. The conservative threshold and
    // dHash candidate overlap favor precision; all suggestions remain editable.
    private let similarityThreshold: Float = 0.16
    func scan(progress: @escaping @Sendable (Double) async -> Void) async throws -> ScanResult {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetched = PHAsset.fetchAssets(with: options)
        var result = ScanResult()
        var features: [Feature] = []
        let total = max(1, fetched.count)
        for index in 0..<fetched.count {
            try Task.checkCancellation()
            let asset = fetched.object(at: index)
            guard asset.mediaType == .image || asset.mediaType == .video else { continue }
            let isVideo = asset.mediaType == .video
            let screenshot = asset.mediaSubtypes.contains(.photoScreenshot)
            let byteCount = await PhotoAccess.localBytes(asset)
            var analysis: (Double, UInt64, VNFeaturePrintObservation)?
            if !isVideo && !screenshot {
                let image = await PhotoAccess.image(asset, size: CGSize(width: 256, height: 256))
                if let cgImage = image?.cgImage {
                    analysis = autoreleasepool { Self.analyze(cgImage) }
                }
            }
            if byteCount == nil || (!isVideo && !screenshot && analysis == nil) { result.unavailable += 1 }
            let item = MediaItem(id: asset.localIdentifier, date: asset.creationDate, bytes: byteCount,
                                 duration: asset.duration, isVideo: isVideo, screenshot: screenshot,
                                 favorite: asset.isFavorite, pixelCount: Int64(asset.pixelWidth) * Int64(asset.pixelHeight),
                                 sharpness: analysis?.0)
            result.items.append(item)
            if let analysis { features.append(Feature(item: item, observation: analysis.2, hash: analysis.1)) }
            if index % 8 == 0 || index == fetched.count - 1 {
                await progress(0.9 * Double(index + 1) / Double(total))
            }
        }
        try Task.checkCancellation()
        result.similar = try await group(features, progress: progress)
        await progress(1)
        return result
    }
    private static func gray(_ image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: width * height)
        let success = data.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return success ? data : nil
    }
    static func laplacianVariance(_ pixels: [UInt8], width: Int, height: Int) -> Double {
        guard width >= 3, height >= 3, pixels.count == width * height else { return 0 }
        var sum = 0.0, sumSquared = 0.0
        let n = (width - 2) * (height - 2)
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let i = y * width + x
                let l = Double(Int(pixels[i - 1]) + Int(pixels[i + 1]) +
                               Int(pixels[i - width]) + Int(pixels[i + width]) - 4 * Int(pixels[i]))
                sum += l
                sumSquared += l * l
            }
        }
        let mean = sum / Double(n)
        return max(0, sumSquared / Double(n) - mean * mean)
    }
    private static func analyze(_ image: CGImage) -> (Double, UInt64, VNFeaturePrintObservation)? {
        guard let pixels = gray(image, width: 128, height: 128), let tiny = gray(image, width: 9, height: 8) else { return nil }
        let variance = laplacianVariance(pixels, width: 128, height: 128)
        var hash: UInt64 = 0
        for y in 0..<8 { for x in 0..<8 {
            if tiny[y * 9 + x] > tiny[y * 9 + x + 1] { hash |= UInt64(1) << (y * 8 + x) }
        } }
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
            guard let print = request.results?.first else { return nil }
            return (variance, hash, print)
        } catch { return nil }
    }
    private func group(_ features: [Feature], progress: @escaping @Sendable (Double) async -> Void) async throws -> [SimilarGroup] {
        var parent = Array(features.indices)
        func root(_ start: Int) -> Int {
            var i = start
            while parent[i] != i { i = parent[i] }
            return i
        }
        // Four 16-bit dHash bands find visually near candidates across dates.
        // Candidates also include nearby shots, while avoiding quadratic all-pairs scans.
        var bands = Array(repeating: [UInt16: [Int]](), count: 4)
        for i in features.indices {
            try Task.checkCancellation()
            var candidates = Set(max(0, i - 30)..<i)
            for b in 0..<4 {
                let key = UInt16(truncatingIfNeeded: features[i].hash >> (b * 16))
                candidates.formUnion(bands[b][key, default: []].suffix(96))
                bands[b][key, default: []].append(i)
            }
            for j in candidates {
                guard root(i) != root(j),
                      (features[i].hash ^ features[j].hash).nonzeroBitCount <= 14 else { continue }
                var distance: Float = 0
                do { try features[i].observation.computeDistance(&distance, to: features[j].observation) }
                catch { continue }
                if distance <= similarityThreshold { parent[root(i)] = root(j) }
            }
            if i % 20 == 0 { await progress(0.9 + 0.1 * Double(i + 1) / Double(max(1, features.count))) }
        }
        var groups: [Int: [MediaItem]] = [:]
        for i in features.indices { groups[root(i), default: []].append(features[i].item) }
        return groups.values.filter { $0.count > 1 }.map { group in
            let ranked = group.sorted {
                if $0.favorite != $1.favorite { return $0.favorite }
                if $0.sharpness != $1.sharpness { return ($0.sharpness ?? 0) > ($1.sharpness ?? 0) }
                if $0.pixelCount != $1.pixelCount { return $0.pixelCount > $1.pixelCount }
                return $0.id < $1.id
            }
            return SimilarGroup(keep: ranked[0], alternatives: Array(ranked.dropFirst()))
        }.sorted { ($0.keep.date ?? .distantPast) > ($1.keep.date ?? .distantPast) }
    }
}
