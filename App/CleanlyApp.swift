import SwiftUI

@main
@MainActor
struct CleanlyApp: App {
    @StateObject private var model = CleanlyModel()
    @StateObject private var purchase = PurchaseService()
    @StateObject private var ads = GoogleAdService()
    @AppStorage("cleanly.onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var observer: LibraryObserver?
    var body: some Scene {
        WindowGroup {
            Group {
                if onboarded { MainView() }
                else { OnboardingView { onboarded = true } }
            }
            .environmentObject(model)
            .environmentObject(purchase)
            .environmentObject(ads)
            .tint(Theme.accent)
            .task {
                if observer == nil { observer = LibraryObserver { [weak model] in model?.refresh() } }
                model.refresh()
                await purchase.start()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    model.refresh()
                    Task { await purchase.refreshEntitlements() }
                }
            }
            .onChange(of: purchase.isPro) { _, pro in if pro { ads.disable() } }
        }
    }
}
