import SwiftUI
import StoreKit

@MainActor
struct PaywallView: View {
    @EnvironmentObject private var purchase: PurchaseService
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = PurchaseService.yearly
    private var product: Product? { purchase.products.first { $0.id == chosen } }
    private var trial: Bool { chosen == PurchaseService.yearly && purchase.yearlyTrialEligible }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "sparkles.rectangle.stack.fill").font(.system(size: 68)).foregroundStyle(Theme.accent)
                    Text("Cleanly Pro").font(.largeTitle.bold())
                    Text("Make space without limits.").font(.title3).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 14) {
                        benefit("Unlimited daily cleaning", "infinity")
                        benefit("All scanning tools", "sparkle.magnifyingglass")
                        benefit("No ads", "nosign")
                        benefit("Private, on-device analysis", "lock.shield")
                    }.frame(maxWidth: .infinity, alignment: .leading).card()
                    if purchase.isPro {
                        Label("You have Cleanly Pro", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.accent)
                    } else if purchase.products.isEmpty {
                        Text("Subscription plans are temporarily unavailable.").foregroundStyle(.secondary)
                        Button("Try Again") { Task { await purchase.load() } }
                        Text("Continue using the free version.").font(.caption)
                    } else {
                        ForEach(purchase.products, id: \.id) { plan in planRow(plan) }
                        if let product {
                            if trial {
                                Text("7 days free, then \(product.displayPrice) per year.").font(.headline)
                            } else if chosen == PurchaseService.yearly {
                                Text("\(product.displayPrice) per year").font(.headline)
                            } else { Text("\(product.displayPrice) per month").font(.headline) }
                            Text("Payment is charged to your Apple Account when you confirm, or when the free trial ends. Subscriptions renew automatically unless canceled at least 24 hours before the current period ends. Manage or cancel in Apple Account settings.")
                                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            PrimaryButton(title: trial ? "Start 7-Day Free Trial" : "Subscribe", icon: "checkmark.seal") {
                                Task { await purchase.purchase(product) }
                            }.disabled(purchase.busy)
                        }
                    }
                    Button("Restore Purchases") { Task { await purchase.restore() } }.disabled(purchase.busy)
                    if purchase.busy { ProgressView() }
                    HStack { Link("Privacy Policy", destination: Theme.privacy); Text("•"); Link("Terms of Use", destination: Theme.terms) }
                        .font(.footnote)
                    Button("Continue Free") { dismiss() }.foregroundStyle(.secondary)
                }.padding(24)
            }.background(Theme.background).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
                .task {
                    if purchase.products.isEmpty { await purchase.load() }
                    if product == nil, let first = purchase.products.first { chosen = first.id }
                }
                .onChange(of: purchase.isPro) { _, pro in if pro { dismiss() } }
                .alert("Cleanly Pro", isPresented: Binding(get: { purchase.message != nil }, set: { if !$0 { purchase.message = nil } })) {
                    Button("OK") { purchase.message = nil }
                } message: { Text(purchase.message ?? "") }
        }
    }
    private func benefit(_ title: LocalizedStringKey, _ icon: String) -> some View {
        Label(title, systemImage: icon).foregroundStyle(.primary).font(.headline)
    }
    private func planRow(_ plan: Product) -> some View {
        Button {
            chosen = plan.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.id == PurchaseService.yearly ? LocalizedStringKey("Yearly") : LocalizedStringKey("Monthly")).font(.headline)
                    Text(plan.id == PurchaseService.yearly ? LocalizedStringKey("\(plan.displayPrice) per year") : LocalizedStringKey("\(plan.displayPrice) per month")).font(.subheadline)
                    if plan.id == PurchaseService.yearly && purchase.yearlyTrialEligible {
                        Text("7-day free trial for eligible subscribers").font(.caption.bold()).foregroundStyle(Theme.accent)
                    }
                }
                Spacer()
                Image(systemName: chosen == plan.id ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(chosen == plan.id ? Theme.accent : Color.secondary)
            }.padding(18).background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).stroke(chosen == plan.id ? Theme.accent : .clear, lineWidth: 2) }
        }.buttonStyle(.plain)
    }
}
