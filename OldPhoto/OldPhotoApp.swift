import StoreKit
import SwiftUI

typealias PremiumRequest = @MainActor (PremiumFeature, @escaping @MainActor (PremiumUse?) -> Void) -> Void

enum Route: Hashable {
    case library, album(UUID), detail(UUID), timeline, settings, family(UUID?)
}

@main
@MainActor
struct OldPhotoApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.purchases)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: Model
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var review
    @State private var path: [Route] = []
    @State private var paywall = false
    @State private var welcome = false
    @State private var offer: PremiumOffer?
    @State private var prepared = false
    @State private var showNotice = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if !prepared || (welcome && paywall) {
                    Paper.background.ignoresSafeArea()
                } else {
                    FinderView(active: path.isEmpty && !paywall && scenePhase == .active, paused: offer != nil,
                               open: { path.append($0) }, upgrade: showPaywall, premium: requestPremium)
                }
            }
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .library: LibraryView(path: $path, upgrade: showPaywall, premium: requestPremium)
                    case .album(let id): AlbumView(id: id, path: $path, premium: requestPremium)
                    case .detail(let id): DetailView(id: id, upgrade: showPaywall, premium: requestPremium)
                    case .timeline: TimelineView(path: $path, premium: requestPremium)
                    case .settings: SettingsView(upgrade: showPaywall, premium: requestPremium, family: { path.append(.family(nil)) })
                    case .family(let id): FamilyView(albumID: id, premium: requestPremium)
                    }
                }
        }
        .tint(Paper.accent)
        .sheet(isPresented: $paywall, onDismiss: { welcome = false }) { PaywallView() }
        .alert(L.t("preview_offer"), isPresented: Binding(
            get: { offer != nil },
            set: { if !$0 { offer = nil } }
        ), presenting: offer) { item in
            Button(L.t("preview_continue")) { accept(item) }
            Button(L.t("cancel"), role: .cancel) {}
        }
        .overlay(alignment: .top) {
            if showNotice, !model.message.isEmpty, !path.isEmpty {
                Text(model.message).font(.footnote.weight(.semibold)).padding(.vertical, 9).padding(.horizontal, 14)
                    .foregroundStyle(Paper.ink).background(.regularMaterial, in: Capsule())
                    .padding(.horizontal, 12).padding(.top, 48)
                    .accessibilityIdentifier("notice")
                    .allowsHitTesting(false)
            }
        }
        .task {
            guard !prepared else { return }
            await model.prepare()
            await purchases.start()
            if Launch.demo, let first = model.scans.first {
                if Launch.has("-shot-library") { path = [.library] }
                if Launch.has("-shot-detail") || Launch.has("-shot-share") || Launch.has("-shot-enlarge") { path = [.detail(first.id)] }
                if Launch.has("-shot-timeline") { path = [.timeline] }
                if Launch.has("-paywall") { paywall = true }
            }
            if !paywall, purchases.takeWelcomeOffer() {
                welcome = true
                paywall = true
            }
            prepared = true
        }
        .onChange(of: scenePhase) { _, value in
            if value == .active, prepared { Task { await purchases.refresh() } }
        }
        .onChange(of: path) {
            if !path.isEmpty { requestReviewIfReady() }
        }
        .onChange(of: model.reviewReady) { _, ready in
            if ready, !path.isEmpty { requestReviewIfReady() }
        }
        .task(id: model.message) {
            guard !model.message.isEmpty else { return }
            showNotice = true
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { showNotice = false }
        }
    }

    private func showPaywall() { paywall = true }

    private func requestPremium(_ feature: PremiumFeature, action: @escaping @MainActor (PremiumUse?) -> Void) {
        if purchases.hasPro {
            action(nil)
        } else if purchases.isPreviewUsed(feature) {
            showPaywall()
        } else if !purchases.isPreviewInProgress(feature) {
            offer = PremiumOffer(feature: feature, action: action)
        }
    }

    private func accept(_ item: PremiumOffer) {
        if purchases.hasPro {
            item.action(nil)
        } else if let use = purchases.beginPreview(item.feature) {
            item.action(use)
        } else if purchases.isPreviewUsed(item.feature) {
            showPaywall()
        }
    }

    private func requestReviewIfReady() {
        guard model.reviewReady, !paywall, offer == nil, scenePhase == .active else { return }
        guard let route = path.last else { return }
        switch route {
        case .library, .album: break
        default: return
        }
        model.dismissReview()
        review()
    }
}
