import SwiftUI

@MainActor
struct TrashView: View {
    @EnvironmentObject private var model: CleanlyModel
    @EnvironmentObject private var purchase: PurchaseService
    let onPro: () -> Void
    @State private var confirmation = false
    @State private var pending: Set<String> = []
    @State private var detail: MediaItem?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.selected.isEmpty {
                    EmptyMessage(title: "Your trash is empty", bodyText: "Stage items from a category or Swipe Mode to review them here.", icon: "tray")
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(model.selected.count) items selected").font(.headline)
                        Text(Theme.bytes(model.stagedBytes)).font(.largeTitle.bold()).foregroundStyle(Theme.accent)
                        Text("Estimated space. Actual recovery may differ.").font(.caption).foregroundStyle(.secondary)
                        if !purchase.isPro {
                            Text("\(model.ledger.remaining) free deletions remaining today").font(.subheadline.bold())
                            if model.selected.count > model.ledger.remaining {
                                Button("Keep only today's allowance") {
                                    let ids = Set(model.selected.prefix(model.ledger.remaining).map(\.id))
                                    model.unstage(model.staged.subtracting(ids))
                                }.disabled(model.ledger.remaining == 0)
                                Button("Unlock Unlimited Cleaning", action: onPro)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).card()
                    Text("Review each item. Deletion requires Apple’s Photos confirmation. Items may remain in Recently Deleted for up to 30 days.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Clear Selection", role: .destructive) { model.clear() }.font(.subheadline.bold())
                    LazyVStack(spacing: 10) {
                        ForEach(model.selected) { item in
                            HStack {
                                Button { detail = item } label: { Thumbnail(item: item, height: 76).frame(width: 86) }.buttonStyle(.plain)
                                VStack(alignment: .leading) {
                                    Text(item.sizeText).font(.headline)
                                    if let date = item.date { Text(date, style: .date).font(.caption).foregroundStyle(.secondary) }
                                    if item.favorite { Label("Favorite", systemImage: "heart.fill").font(.caption).foregroundStyle(.pink) }
                                }
                                Spacer()
                                Button { model.unstage([item.id]) } label: {
                                    Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(.red)
                                }.buttonStyle(.plain).accessibilityLabel("Remove from trash")
                            }.card()
                        }
                    }
                }
            }.padding()
        }.background(Theme.background).navigationTitle("Review Trash")
        .safeAreaInset(edge: .bottom) {
            if !model.selected.isEmpty {
                VStack(spacing: 8) {
                    if model.deleting { ProgressView("Waiting for Photos…") }
                    PrimaryButton(title: "Delete Selected", icon: "trash.fill", tint: .red) {
                        model.ledger.rollover()
                        if !purchase.isPro && model.selected.count > model.ledger.remaining { onPro(); return }
                        pending = model.staged; confirmation = true
                    }.disabled(model.deleting || model.scanning || !purchase.ready)
                }.padding().background(.bar)
            }
        }
        .disabled(model.deleting)
        .confirmationDialog("Delete selected items?", isPresented: $confirmation, titleVisibility: .visible) {
            Button("Continue to Photos Confirmation", role: .destructive) {
                let snapshot = pending
                Task { await model.deleteReviewed(ids: snapshot, purchase: purchase) }
            }
            Button("Cancel", role: .cancel) { pending = [] }
        } message: { Text("Review complete? iOS will ask you to confirm deletion.") }
        .sheet(item: $detail) { MediaDetail(item: $0) }
    }
}
@MainActor
struct SummaryView: View {
    let receipt: DeletionReceipt
    @EnvironmentObject private var model: CleanlyModel
    @Environment(\.dismiss) private var dismiss
    @State private var animate = false
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ZStack {
                    ForEach(0..<12) { i in
                        Circle().fill([Color.teal, .cyan, .orange, .pink][i % 4])
                            .frame(width: 9, height: 9)
                            .offset(x: animate ? cos(Double(i) * .pi / 6) * 112 : 0,
                                    y: animate ? sin(Double(i) * .pi / 6) * 112 : 0)
                            .opacity(animate ? 0.9 : 0)
                    }
                    Circle().fill(Theme.accent.opacity(0.13)).frame(width: 164, height: 164)
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 100)).foregroundStyle(Theme.accent)
                        .scaleEffect(animate ? 1 : 0.5)
                }.frame(height: 240)
                Text("Space Freed").font(.largeTitle.bold())
                Text(Theme.bytes(receipt.estimatedBytes)).font(.system(size: 50, weight: .bold, design: .rounded)).foregroundStyle(Theme.accent)
                Text("\(receipt.count) items moved to Recently Deleted").font(.headline).multilineTextAlignment(.center)
                if receipt.unknownCount > 0 { Text("Some item sizes were unavailable.").font(.caption).foregroundStyle(.secondary) }
                Text("This is an estimated recovery. To reclaim the space immediately, open Recently Deleted in Photos and permanently remove items only if you are sure.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                VStack(spacing: 10) {
                    Text("Lifetime Cleanup").font(.headline)
                    Text(Theme.bytes(model.ledger.lifetimeBytes)).font(.title.bold()).foregroundStyle(Theme.accent)
                    Text("\(model.ledger.lifetimeCount) items cleaned").font(.subheadline)
                }.frame(maxWidth: .infinity).card()
                PrimaryButton(title: "Done", icon: "checkmark") { dismiss() }
            }.padding(24)
        }.background(Theme.background)
            .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.65)) { animate = true } }
            .sensoryFeedback(.success, trigger: animate)
    }
}
