//  MagicTrickCamApp.swift

import SwiftUI

@main
struct MagicTrickCamApp: App {
    @State private var purchases = PurchaseService(adaptyKey: AppEnvironment.isRunningTests ? nil : AdaptyKey.fromBundle)
    @State private var watchLink = WatchLink()
    /// The one stage for the whole app run: placed items and cues live here.
    @State private var stage = StageStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LaunchOptions.applyBeforeFirstFrame()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(purchases)
                .environment(watchLink)
                .environment(stage)
                .appRoot()
                .onAppear { [stage] in watchLink.onGesture = { stage.handle($0) } }
                .task { await purchases.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await purchases.refreshEntitlements() }
            }
        }
    }
}
