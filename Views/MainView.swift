import SwiftUI
import UIKit
import Photos
import PhotosUI
import StoreKit

@MainActor
struct MainView: View {
    @EnvironmentObject private var model: CleanlyModel
    @EnvironmentObject private var purchase: PurchaseService
    @EnvironmentObject private var ads: GoogleAdService
    @State private var selectedTab = 0
    @State private var paywall = false
    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { DashboardView(onPro: { paywall = true }, onTrash: { selectedTab = 1 }) }
                .tabItem { Label("Clean", systemImage: "sparkles") }.tag(0)
            NavigationStack { TrashView(onPro: { paywall = true }) }
                .tabItem { Label("Review", systemImage: "trash") }.badge(model.staged.count).tag(1)
            NavigationStack { SettingsView(onPro: { paywall = true }) }
                .tabItem { Label("Settings", systemImage: "gearshape") }.tag(2)
        }
        .sheet(isPresented: $paywall) { PaywallView() }
        .sheet(item: $model.receipt, onDismiss: { ads.showInterstitial(isPro: purchase.isPro) }) { receipt in
            SummaryView(receipt: receipt)
        }
        .alert("Cleanly", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK", role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
        .task(id: "\(purchase.ready)-\(purchase.isPro)") {
            if purchase.ready && !purchase.isPro { await ads.prepare(isPro: false) }
            else { ads.disable() }
        }
    }
}
@MainActor
struct DashboardView: View {
    @EnvironmentObject private var model: CleanlyModel
    @EnvironmentObject private var purchase: PurchaseService
    @EnvironmentObject private var ads: GoogleAdService
    let onPro: () -> Void
    let onTrash: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                storageCard
                if model.lowStorage {
                    Label("Storage is low. Review large videos first to make room.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).font(.subheadline).card()
                }
                if !model.authorized { accessCard }
                else {
                    if model.authorization == .limited {
                        VStack(alignment: .leading) {
                            Text("Limited library access").font(.headline)
                            Text("Results include only the photos you have shared.").font(.subheadline).foregroundStyle(.secondary)
                            Button("Manage Photo Access") {
                                if let controller = GoogleAdService.presenter() {
                                    PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: controller)
                                }
                            }.font(.subheadline.bold())
                        }.frame(maxWidth: .infinity, alignment: .leading).card()
                    }
                    scanCard
                    if model.scanned && model.result.unavailable > 0 {
                        Text("Some items have unavailable sizes or previews. They are never downloaded from iCloud.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    categoryCards
                    if !model.staged.isEmpty {
                        PrimaryButton(title: "Review Trash", icon: "trash", action: onTrash)
                    }
                }
                if !purchase.isPro {
                    Button(action: onPro) {
                        HStack(spacing: 14) {
                            Image(systemName: "crown.fill").foregroundStyle(.yellow).font(.title2)
                            VStack(alignment: .leading) {
                                Text("Cleanly Pro").font(.headline)
                                Text("Unlimited cleaning. No ads.").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(); Image(systemName: "chevron.forward")
                        }.card()
                    }.buttonStyle(.plain)
                    if ads.canShow { AdBanner(unitID: ads.bannerID).frame(width: 320, height: 50).frame(maxWidth: .infinity) }
                }
            }.padding()
        }.background(Theme.background).navigationTitle("Cleanly").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !purchase.isPro { Button(action: onPro) { Image(systemName: "crown.fill").foregroundStyle(.orange) }.accessibilityLabel("Cleanly Pro") }
            }
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Make room for life.").font(.largeTitle.bold()).tracking(-1.3)
            Text("A little more space, a little less clutter.").font(.subheadline).foregroundStyle(.secondary)
        }
    }
    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("iPhone Storage", systemImage: "internaldrive.fill").font(.headline)
                Spacer()
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Refresh storage")
            }
            HStack(spacing: 22) {
                ZStack {
                    Circle().stroke(Theme.accent.opacity(0.13), lineWidth: 13)
                    Circle().trim(from: 0, to: model.storage.fraction)
                        .stroke(AngularGradient(colors: [.teal, .cyan, Theme.accent], center: .center), style: StrokeStyle(lineWidth: 13, lineCap: .round))
                        .rotationEffect(.degrees(-90)).animation(.smooth, value: model.storage.fraction)
                    VStack(spacing: 2) {
                        Text(model.storage.total > 0 ? model.storage.fraction.formatted(.percent.precision(.fractionLength(0))) : "—").font(.title2.bold().monospacedDigit())
                        Text("Used").font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(width: 112, height: 112)
                    .accessibilityLabel("Used storage")
                VStack(alignment: .leading, spacing: 10) {
                    metric("Used", model.storage.total > 0 ? Theme.bytes(model.storage.used) : "—", color: .teal)
                    metric("Free", model.storage.total > 0 ? Theme.bytes(model.storage.free) : "—", color: .secondary)
                    metric("Total", model.storage.total > 0 ? Theme.bytes(model.storage.total) : "—", color: .secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                VStack(alignment: .leading) {
                    Text("Reclaimable Space").font(.subheadline).foregroundStyle(.secondary)
                    Text(model.scanned ? Theme.bytes(model.result.reclaimable) : "—")
                        .font(.largeTitle.bold().monospacedDigit()).foregroundStyle(Theme.accent)
                }
                Spacer()
                Image(systemName: "sparkle.magnifyingglass").font(.largeTitle).foregroundStyle(Theme.accent)
            }
            Text("Estimate from suggested items, counted once.").foregroundStyle(.secondary).font(.caption)
        }.card()
    }
    private func metric(_ key: LocalizedStringKey, _ value: String, color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(key).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.subheadline.bold()).monospacedDigit()
        }
    }
    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Photos access needed", systemImage: "lock.shield").font(.headline)
            Text("Allow access to scan your library. Photos never leave your device.").foregroundStyle(.secondary)
            PrimaryButton(title: "Allow Photo Access", icon: "photo") {
                if model.authorization == .denied || model.authorization == .restricted {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } else { Task { await model.requestAccess() } }
            }
        }.card()
    }
    private var scanCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.scanning {
                HStack { Text("Scanning locally…").font(.headline); Spacer(); Text(model.progress.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit() }
                ProgressView(value: model.progress).tint(Theme.accent).animation(.smooth, value: model.progress)
                Button("Cancel Scan") { model.cancelScan() }.foregroundStyle(.secondary)
            } else {
                PrimaryButton(title: model.scanned ? "Scan Again" : "Quick Scan", icon: "sparkle.magnifyingglass") { model.startScan() }
                Text(model.scanned ? LocalizedStringKey("Your library is ready to review.") : LocalizedStringKey("Find space without uploading a single photo."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.card()
    }
    private var categoryCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Clean by category").font(.title2.bold())
            ForEach(model.lowStorage ? [.videos, .similar, .screenshots, .blurry, .swipe] : CleanCategory.allCases) { category in
                NavigationLink {
                    if category == .swipe { SwipeView(onReview: onTrash) }
                    else { CategoryView(category: category, onReview: onTrash) }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: category.icon).font(.title2.bold()).frame(width: 52, height: 52)
                            .foregroundStyle(category.tint).background(category.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(category.title).font(.headline)
                            let items = model.result.category(category)
                            if model.scanned { Text("\(items.count) items").font(.caption).foregroundStyle(.secondary) }
                            else { Text("Scan to discover").font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if model.scanned && category != .swipe {
                            Text(Theme.bytes(model.result.category(category).compactMap(\.bytes).reduce(0,+))).font(.caption.bold()).foregroundStyle(category.tint)
                        }
                        Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.secondary)
                    }.card()
                }.buttonStyle(.plain).disabled(!model.scanned || model.scanning)
            }
        }
    }
}
