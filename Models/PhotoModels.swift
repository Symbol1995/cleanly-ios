import Foundation
import SwiftUI

enum CleanCategory: String, CaseIterable, Identifiable {
    case similar, screenshots, videos, blurry, swipe
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .similar: "Similar Photos"
        case .screenshots: "Screenshots"
        case .videos: "Large Videos"
        case .blurry: "Blurry Photos"
        case .swipe: "Swipe Mode"
        }
    }
    var icon: String {
        switch self {
        case .similar: "photo.on.rectangle.angled"
        case .screenshots: "iphone"
        case .videos: "film"
        case .blurry: "camera.filters"
        case .swipe: "hand.draw"
        }
    }
    var tint: Color {
        switch self {
        case .similar: .indigo
        case .screenshots: .cyan
        case .videos: .orange
        case .blurry: .pink
        case .swipe: .teal
        }
    }
}

struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String
    let date: Date?
    let bytes: Int64?
    let duration: Double
    let isVideo: Bool
    let screenshot: Bool
    let favorite: Bool
    let pixelCount: Int64
    let sharpness: Double?
    var sizeText: String {
        bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
            ?? String(localized: "Size unavailable")
    }
    var durationText: String {
        let seconds = Int(duration.rounded())
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

struct SimilarGroup: Identifiable, Sendable {
    let keep: MediaItem
    let alternatives: [MediaItem]
    var id: String { keep.id }
    var all: [MediaItem] { [keep] + alternatives }
}

struct ScanResult: Sendable {
    var items: [MediaItem] = []
    var similar: [SimilarGroup] = []
    var unavailable: Int = 0
    var screenshots: [MediaItem] { items.filter(\.screenshot) }
    var videos: [MediaItem] {
        items.filter(\.isVideo).sorted { ($0.bytes ?? -1) > ($1.bytes ?? -1) }
    }
    var blurry: [MediaItem] {
        items.filter { !$0.isVideo && !$0.screenshot && ($0.sharpness.map { $0 < 65 } ?? false) }
            .sorted { ($0.sharpness ?? 0) < ($1.sharpness ?? 0) }
    }
    var recommended: Set<String> {
        Set(similar.flatMap(\.alternatives).map(\.id))
            .union(screenshots.map(\.id))
            .union(blurry.map(\.id))
            .union(videos.filter { ($0.bytes ?? 0) >= 100_000_000 }.map(\.id))
    }
    var reclaimable: Int64 {
        let ids = recommended
        return items.filter { ids.contains($0.id) }.compactMap(\.bytes).reduce(0, +)
    }
    func category(_ category: CleanCategory) -> [MediaItem] {
        switch category {
        case .similar: similar.flatMap(\.all)
        case .screenshots: screenshots
        case .videos: videos
        case .blurry: blurry
        case .swipe: items
        }
    }
    mutating func remove(_ ids: Set<String>) {
        items.removeAll { ids.contains($0.id) }
        similar = similar.compactMap { group in
            let remaining = group.all.filter { !ids.contains($0.id) }
            guard remaining.count > 1, let keep = remaining.first else { return nil }
            return SimilarGroup(keep: keep, alternatives: Array(remaining.dropFirst()))
        }
    }
}

struct StorageSnapshot: Sendable {
    let total: Int64
    let free: Int64
    var used: Int64 { max(0, total - free) }
    var fraction: Double { total > 0 ? min(1, Double(used) / Double(total)) : 0 }
    static let empty = StorageSnapshot(total: 0, free: 0)
}
struct DeletionReceipt: Identifiable, Sendable {
    let id = UUID()
    let count: Int
    let estimatedBytes: Int64
    let unknownCount: Int
}
