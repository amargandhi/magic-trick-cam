//  RootView.swift
//  The app's frame. NavigationSplitView shows one column when the window is narrow (iPhone, iPhone Duo
//  closed) and two panes when it is wide (iPhone Duo open, iPad, large iPhones in landscape).
//  The selection lives here, so folding or unfolding mid-flow keeps the person's place.

import SwiftUI

struct RootView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(StorageKey.onboardingCompleted) private var onboardingCompleted = false
    @State private var selection: SampleItem.ID?
    @State private var paywall: Placement?

    var body: some View {
        NavigationSplitView {
            HomeView(selection: $selection, showPaywall: { paywall = $0 })
                .navigationSplitViewColumnWidth(min: Layout.sidebarMin, ideal: Layout.sidebarIdeal, max: Layout.sidebarMax)
        } detail: {
            ItemDetailView(item: selectedItem, showPaywall: { paywall = $0 })
        }
        .navigationSplitViewStyle(.balanced)
        .paywallPresenter($paywall)
        .fullScreenCover(isPresented: showsOnboarding) {
            OnboardingView { onboardingCompleted = true }
        }
        .onChange(of: horizontalSizeClass, initial: true) { _, sizeClass in
            // Wide window: fill the detail pane instead of leaving it empty.
            if sizeClass == .regular, selection == nil {
                selection = SampleItem.all.first?.id
            }
        }
        .task { open(LaunchScreen.requested) }
    }

    private var selectedItem: SampleItem? {
        SampleItem.all.first { $0.id == selection }
    }

    private var showsOnboarding: Binding<Bool> {
        Binding(get: { !onboardingCompleted }, set: { onboardingCompleted = !$0 })
    }

    /// Debug launch argument `-screen <name>`; see LaunchScreen.swift. Onboarding state is already set
    /// before the first frame by `LaunchOptions.applyBeforeFirstFrame()`.
    private func open(_ screen: LaunchScreen?) {
        guard let screen else { return }
        switch screen {
        case .detail:
            selection = SampleItem.all.first { !$0.isPro }?.id
        case .locked:
            selection = SampleItem.all.first { $0.isPro }?.id
        case .paywall, .success:
            paywall = .paywallSettings
        default:
            break   // onboarding, home, and screens that open themselves (see LaunchScreen.swift)
        }
    }
}

#Preview {
    RootView()
        .environment(PurchaseService(adaptyKey: nil))
        .environment(WatchLink())
        .appRoot()
}
