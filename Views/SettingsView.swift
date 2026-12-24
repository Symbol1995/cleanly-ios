import SwiftUI
import StoreKit
import UIKit

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var model: CleanlyModel
    @EnvironmentObject private var purchase: PurchaseService
    @EnvironmentObject private var ads: GoogleAdService
    let onPro: () -> Void
    var body: some View {
        List {
            Section("Membership") {
                if purchase.isPro { Label("Cleanly Pro active", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.accent) }
                else { Button(action: onPro) { Label("Upgrade to Pro", systemImage: "crown") } }
                Button("Restore Purchases") { Task { await purchase.restore() } }
                Button("Manage Subscription") {
                    Task {
                        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }) {
                            do { try await AppStore.showManageSubscriptions(in: scene) }
                            catch { purchase.message = String(localized: "Subscription settings could not be opened.") }
                        }
                    }
                }
            }
            Section("Lifetime Cleanup") {
                LabeledContent("Items Cleaned", value: model.ledger.lifetimeCount.formatted())
                LabeledContent("Estimated Space Recovered", value: Theme.bytes(model.ledger.lifetimeBytes))
                if !purchase.isPro { LabeledContent("Free Deletions Left Today", value: model.ledger.remaining.formatted()) }
            }
            Section("Privacy & Permissions") {
                Button("Photo Access Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                if !purchase.isPro && ads.enabled && ads.privacyOptionsRequired {
                    Button("Ad Privacy Options") { Task { await ads.privacyOptions() } }
                }
                Link("Privacy Policy", destination: Theme.privacy)
                Link("Terms of Use", destination: Theme.terms)
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                Text("Cleanly processes photos locally and never deletes items without your confirmation.").font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle("Settings")
            .alert("Cleanly Pro", isPresented: Binding(get: { purchase.message != nil }, set: { if !$0 { purchase.message = nil } })) {
                Button("OK") { purchase.message = nil }
            } message: { Text(purchase.message ?? "") }
    }
}
