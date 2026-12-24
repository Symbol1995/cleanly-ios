import SwiftUI

@MainActor
struct OnboardingView: View {
    @EnvironmentObject private var model: CleanlyModel
    let onDone: () -> Void
    @State private var page = 0
    private let icons = ["sparkles", "lock.shield.fill", "photo.on.rectangle.angled"]
    private let titles: [LocalizedStringKey] = ["A fresh start for your iPhone", "Your photos stay yours", "Ready when you are"]
    private let descriptions: [LocalizedStringKey] = [
        "Find similar photos, screenshots, blurry shots and large videos. Keep the memories you love.",
        "Cleanly analyzes your library on your iPhone. No account, no photo uploads. You approve every deletion.",
        "Choose full or limited Photos access. You can scan for free and clean up to 20 items every day."
    ]
    var body: some View {
        VStack {
            HStack { Spacer(); Button("Skip", action: onDone).foregroundStyle(.secondary) }.padding()
            TabView(selection: $page) {
                ForEach(0..<3) { index in
                    VStack(spacing: 24) {
                        ZStack {
                            Circle().fill(Theme.accent.opacity(0.10)).frame(width: 238, height: 238)
                            Circle().strokeBorder(Theme.accent.opacity(0.20), style: StrokeStyle(lineWidth: 2, dash: [8, 8])).frame(width: 265, height: 265)
                            Image(systemName: icons[index]).font(.system(size: 100, weight: .light)).foregroundStyle(Theme.accent)
                        }
                        Text(titles[index]).font(.largeTitle.bold()).multilineTextAlignment(.center)
                        Text(descriptions[index]).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.padding(30).tag(index)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 8) {
                ForEach(0..<3) { index in Capsule().fill(page == index ? Theme.accent : .secondary.opacity(0.2)).frame(width: index == page ? 24 : 8, height: 8) }
            }
            VStack(spacing: 12) {
                PrimaryButton(title: page == 2 ? "Allow Photo Access" : "Continue", icon: page == 2 ? "photo" : "arrow.forward") {
                    if page == 2 { Task { await model.requestAccess(); onDone() } }
                    else { withAnimation(.easeInOut) { page += 1 } }
                }
                if page == 2 { Button("Not Now", action: onDone).font(.subheadline) }
                Link("Privacy Policy", destination: Theme.privacy).font(.caption).foregroundStyle(.secondary)
            }.padding(24)
        }.background(Theme.background).sensoryFeedback(.selection, trigger: page)
    }
}
