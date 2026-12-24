import SwiftUI
import AVKit

@MainActor
struct CategoryView: View {
    enum Sort: String, CaseIterable {
        case size, date
        var title: LocalizedStringKey { self == .size ? "Size" : "Date" }
    }
    let category: CleanCategory
    let onReview: () -> Void
    @EnvironmentObject private var model: CleanlyModel
    @State private var sort: Sort = .size
    @State private var picked: Set<String> = []
    @State private var detail: MediaItem?
    @State private var initialized = false
    @State private var inlineVideo: String?
    @State private var selectionFeedback = 0
    private var items: [MediaItem] {
        let list = model.result.category(category)
        if sort == .size { return list.sorted { ($0.bytes ?? -1) > ($1.bytes ?? -1) } }
        return list.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }
    private var candidates: Set<String> { Set(items.map(\.id)) }
    private var removable: Set<String> {
        category == .similar ? Set(model.result.similar.flatMap(\.alternatives).map(\.id)) : candidates
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if items.isEmpty {
                    EmptyMessage(title: "Nothing to clean here", bodyText: "Run another scan after adding new photos.", icon: category.icon)
                } else {
                    HStack {
                        Button(picked.isSuperset(of: removable) ? LocalizedStringKey("Deselect All") : LocalizedStringKey("Select All")) {
                            if picked.isSuperset(of: removable) { picked.removeAll() } else { picked.formUnion(removable) }
                            selectionFeedback += 1
                        }.font(.subheadline.bold())
                        Spacer()
                        if category != .similar {
                            Picker("Sort", selection: $sort) {
                                ForEach(Sort.allCases, id: \.self) { Text($0.title).tag($0) }
                            }.pickerStyle(.menu)
                        }
                    }
                    if category == .similar {
                        Text("The best suggested shot is marked Keep, prioritizing favorites and sharpness. Review every photo.").font(.footnote).foregroundStyle(.secondary)
                        ForEach(model.result.similar) { group in
                            VStack(alignment: .leading, spacing: 10) {
                                Text("\(group.all.count) similar photos").font(.headline)
                                row(group.keep, keep: true)
                                ForEach(group.alternatives) { row($0, keep: false) }
                            }.card()
                        }
                    } else {
                        if category == .blurry { Text("Sharpness is an estimate. Intentional blur can be artistic.").font(.footnote).foregroundStyle(.secondary) }
                        LazyVStack(spacing: 10) {
                            ForEach(items) { item in
                                VStack(spacing: 10) {
                                    row(item, keep: false)
                                    if category == .videos && inlineVideo == item.id {
                                        InlineVideoPreview(item: item)
                                    }
                                }.card()
                            }
                        }
                    }
                }
            }.padding()
        }.background(Theme.background).navigationTitle(category.title).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !items.isEmpty {
                VStack(spacing: 9) {
                    Text("\(picked.intersection(candidates).count) selected").font(.subheadline).foregroundStyle(.secondary)
                    PrimaryButton(title: "Stage for Review", icon: "tray.and.arrow.down") {
                        model.unstage(candidates.subtracting(picked))
                        model.stage(picked.intersection(candidates))
                        onReview()
                    }.disabled(picked.isEmpty && model.staged.intersection(candidates).isEmpty)
                }.padding().background(.bar)
            }
        }
        .onAppear {
            if !initialized {
                picked = model.staged.intersection(candidates)
                if category == .similar { picked.formUnion(removable) }
                initialized = true
            }
        }
        .onChange(of: candidates) { _, available in picked.formIntersection(available) }
        .sensoryFeedback(.selection, trigger: selectionFeedback)
        .sheet(item: $detail) { MediaDetail(item: $0) }
    }
    private func row(_ item: MediaItem, keep: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                if item.isVideo {
                    withAnimation(.smooth) { inlineVideo = inlineVideo == item.id ? nil : item.id }
                } else { detail = item }
            } label: { Thumbnail(item: item, height: 78).frame(width: 88) }.buttonStyle(.plain)
                .accessibilityLabel("Preview")
            VStack(alignment: .leading, spacing: 4) {
                if keep { Label("Keep", systemImage: "checkmark.shield.fill").font(.caption.bold()).foregroundStyle(.green) }
                if let date = item.date { Text(date, style: .date).font(.subheadline) }
                Text(item.sizeText).font(.caption).foregroundStyle(.secondary)
                if item.isVideo { Text(item.durationText).font(.caption.monospacedDigit()) }
                if item.favorite { Image(systemName: "heart.fill").foregroundStyle(.pink).accessibilityLabel("Favorite") }
            }
            Spacer()
            Button {
                if picked.contains(item.id) { picked.remove(item.id) } else { picked.insert(item.id) }
                selectionFeedback += 1
            } label: {
                Image(systemName: picked.contains(item.id) ? "checkmark.circle.fill" : "circle")
                    .font(.title).foregroundStyle(picked.contains(item.id) ? Theme.accent : Color.secondary)
            }.buttonStyle(.plain).accessibilityLabel(picked.contains(item.id) ? Text("Deselect") : Text("Select"))
                .accessibilityAddTraits(picked.contains(item.id) ? .isSelected : [])
        }
    }
}


@MainActor
private struct InlineVideoPreview: View {
    let item: MediaItem
    @State private var player: AVPlayer?
    @State private var loaded = false
    var body: some View {
        Group {
            if let player { VideoPlayer(player: player).frame(height: 220) }
            else if loaded {
                Text("Preview unavailable").font(.caption).foregroundStyle(.secondary)
            } else { ProgressView().frame(height: 100) }
        }.clipShape(RoundedRectangle(cornerRadius: 12))
        .task(id: item.id) {
            let video = await PhotoAccess.video(item.id)
            guard !Task.isCancelled else { return }
            if let video { player = AVPlayer(playerItem: video) }
            loaded = true
        }.onDisappear { player?.pause() }
    }
}
