//  MagicTrickCamApp.swift

import SwiftUI

@main
struct MagicTrickCamApp: App {
    @State private var purchases = PurchaseService(adaptyKey: AppEnvironment.isRunningTests ? nil : AdaptyKey.fromBundle)
    @State private var watchLink = WatchLink()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LaunchOptions.applyBeforeFirstFrame()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(purchases)
                .environment(watchLink)
                .appRoot()
                .task { await purchases.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await purchases.refreshEntitlements() }
            }
        }
    }
}
