//  MagicTrickCamApp.swift

import SwiftUI

@main
struct MagicTrickCamApp: App {
    @State private var purchases = PurchaseService(adaptyKey: AppEnvironment.isRunningTests ? nil : AdaptyKey.fromBundle)
    @State private var watchLink: WatchLink
    /// The backup remote: nods and shakes from AirPods.
    @State private var headLink: HeadLink
    /// "Record my move": custom triggers recorded from the Watch or AirPods.
    @State private var moveRecorder: MoveRecorder
    /// The one stage for the whole app run: placed items and cues live here.
    @State private var stage = StageStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LaunchOptions.applyBeforeFirstFrame()
        let watch = WatchLink(), head = HeadLink()
        _watchLink = State(initialValue: watch)
        _headLink = State(initialValue: head)
        _moveRecorder = State(initialValue: MoveRecorder(watchLink: watch, headLink: head))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(purchases)
                .environment(watchLink)
                .environment(headLink)
                .environment(moveRecorder)
                .environment(stage)
                .appRoot()
                .onAppear { [stage] in
                    watchLink.onGesture = { stage.handle($0) }
                    headLink.onGesture = { stage.handle($0) }
                    stage.triggerPreference = { [watchLink, headLink] in
                        let wrist: [WristGesture] = [.raise, .turn, .tap]
                        let head: [WristGesture] = [.nod, .shake]
                        if watchLink.status() == .live { return wrist + head }
                        if headLink.status() == .live { return head + wrist }
                        return wrist + head
                    }
                    if !AppEnvironment.isRunningTests { headLink.start() }
                }
                .task { await purchases.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await purchases.refreshEntitlements() }
            }
        }
    }
}
