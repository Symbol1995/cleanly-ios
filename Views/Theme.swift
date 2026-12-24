import SwiftUI
import AVKit
import UIKit

enum Theme {
    static let accent = Color(red: 0.06, green: 0.58, blue: 0.49)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let background = Color(uiColor: .systemGroupedBackground)
    static let privacy = URL(string: "https://symbol1995.github.io/meme-creator-privacy-policy/cleanly/")!
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
}
@MainActor
struct PrimaryButton: View {
    let title: LocalizedStringKey
    var icon: String = "arrow.right"
    var tint: Color = Theme.accent
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
                .foregroundStyle(.white).background(tint, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain)
    }
}
@MainActor
struct Surface: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(18).background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
    }
}
extension View { @MainActor func card() -> some View { modifier(Surface()) } }
@MainActor
struct Thumbnail: View {
    let item: MediaItem
    var height: CGFloat = 88
    @State private var image: UIImage?
    @State private var loaded = false
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color(uiColor: .tertiarySystemFill))
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                } else if loaded {
                    Image(systemName: item.isVideo ? "film" : "photo").font(.title2).foregroundStyle(.secondary)
                } else { ProgressView() }
                if item.isVideo {
                    Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.white).shadow(radius: 3)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .frame(height: height)
        .task(id: item.id) {
            image = nil; loaded = false
            let value = await PhotoAccess.thumbnail(item.id, size: CGSize(width: 350, height: 350))
            guard !Task.isCancelled else { return }
            image = value; loaded = true
        }
        .accessibilityLabel(item.isVideo ? Text("Video preview") : Text("Photo preview"))
    }
}
@MainActor
struct EmptyMessage: View {
    let title: LocalizedStringKey
    let bodyText: LocalizedStringKey
    let icon: String
    var body: some View {
        ContentUnavailableView(title, systemImage: icon, description: Text(bodyText))
    }
}
@MainActor
struct MediaDetail: View {
    let item: MediaItem
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var loaded = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if item.isVideo, let player {
                    VideoPlayer(player: player).clipShape(RoundedRectangle(cornerRadius: 16))
                } else if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                } else if loaded {
                    EmptyMessage(title: "Preview unavailable", bodyText: "This item may be stored in iCloud. Cleanly never downloads photos.", icon: "icloud.slash")
                } else { ProgressView() }
                Text(item.sizeText).font(.headline)
                if item.isVideo { Text(item.durationText).foregroundStyle(.secondary) }
                if let date = item.date { Text(date, style: .date).foregroundStyle(.secondary) }
            }
            .padding().navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task(id: item.id) {
                if item.isVideo {
                    let avItem = await PhotoAccess.video(item.id)
                    if !Task.isCancelled, let avItem { player = AVPlayer(playerItem: avItem) }
                } else {
                    let photo = await PhotoAccess.thumbnail(item.id, size: CGSize(width: 1400, height: 1400))
                    if !Task.isCancelled { image = photo }
                }
                loaded = true
            }
            .onDisappear { player?.pause() }
        }
    }
}
