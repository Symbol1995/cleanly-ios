import SwiftUI

@MainActor
struct SwipeView: View {
    @EnvironmentObject private var model: CleanlyModel
    let onReview: () -> Void
    private struct Decision {
        let item: MediaItem
        let previouslyStaged: Bool
    }
    @State private var deck: [MediaItem] = []
    @State private var history: [Decision] = []
    @State private var offset: CGSize = .zero
    @State private var initialized = false
    @State private var feedback = 0
    @State private var detail: MediaItem?
    private var current: MediaItem? { deck.first }
    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("\(history.count) reviewed").font(.subheadline.bold()).monospacedDigit()
                Spacer()
                Button { undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }.disabled(history.isEmpty)
            }
            ProgressView(value: Double(history.count), total: Double(max(1, history.count + deck.count)))
                .tint(Theme.accent)
            if let item = current {
                ZStack {
                    if deck.count > 1 {
                        RoundedRectangle(cornerRadius: 28).fill(Theme.surface).padding(10).offset(y: 12)
                    }
                    VStack(spacing: 8) {
                        Button { detail = item } label: {
                            Thumbnail(item: item, height: 330).padding(8)
                        }.buttonStyle(.plain)
                        HStack {
                            Text(item.sizeText).font(.subheadline.bold())
                            Spacer()
                            if let date = item.date { Text(date, style: .date).font(.caption).foregroundStyle(.secondary) }
                        }.padding(.horizontal)
                        if item.favorite { Label("Favorite", systemImage: "heart.fill").font(.caption).foregroundStyle(.pink) }
                    }.padding(.bottom, 14).background(Theme.surface, in: RoundedRectangle(cornerRadius: 26))
                    .overlay(alignment: .top) {
                        if abs(offset.width) > 30 {
                            Label(offset.width > 0 ? LocalizedStringKey("Keep") : LocalizedStringKey("Trash"), systemImage: offset.width > 0 ? "checkmark" : "trash")
                                .font(.title2.bold()).padding().background(.ultraThinMaterial, in: Capsule())
                                .foregroundStyle(offset.width > 0 ? .green : .red).padding()
                        }
                    }
                    .offset(offset).rotationEffect(.degrees(Double(offset.width) / 18))
                    .gesture(DragGesture().onChanged { offset = $0.translation }.onEnded {
                        if $0.translation.width > 100 { decide(trash: false) }
                        else if $0.translation.width < -100 { decide(trash: true) }
                        else { withAnimation(.spring) { offset = .zero } }
                    })
                }
                HStack(spacing: 14) {
                    PrimaryButton(title: "Trash", icon: "trash", tint: .red) { decide(trash: true) }
                    PrimaryButton(title: "Keep", icon: "checkmark", tint: Theme.accent) { decide(trash: false) }
                }.environment(\.layoutDirection, .leftToRight)
                Text("Swipe left to trash, right to keep. Nothing is deleted yet.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            } else {
                EmptyMessage(title: "Review complete", bodyText: "All choices can still be changed in Review Trash.", icon: "checkmark.seal")
            }
            Spacer(minLength: 0)
            PrimaryButton(title: "Review Trash", icon: "tray.and.arrow.down", action: onReview)
        }.padding().background(Theme.background).navigationTitle("Swipe Mode").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !initialized { deck = model.result.items; initialized = true }
        }
        .onChange(of: model.result.items) { _, available in
            let ids = Set(available.map(\.id))
            deck.removeAll { !ids.contains($0.id) }
            history.removeAll { !ids.contains($0.item.id) }
        }
        .sensoryFeedback(.selection, trigger: feedback)
        .sheet(item: $detail) { MediaDetail(item: $0) }
    }
    private func decide(trash: Bool) {
        guard let item = current else { return }
        let previous = model.staged.contains(item.id)
        if trash { model.stage([item.id]) } else { model.unstage([item.id]) }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
            history.append(Decision(item: item, previouslyStaged: previous))
            deck.removeFirst()
            offset = .zero
        }
        feedback += 1
    }
    private func undo() {
        guard let decision = history.popLast() else { return }
        if decision.previouslyStaged { model.stage([decision.item.id]) }
        else { model.unstage([decision.item.id]) }
        withAnimation(.spring) { deck.insert(decision.item, at: 0) }
        feedback += 1
    }
}
