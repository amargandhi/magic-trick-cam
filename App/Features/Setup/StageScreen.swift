//  StageScreen.swift
//  The app's one root screen: a single StageView, full-bleed, for the whole app run, with either the setup
//  controls or the perform controls layered over it. Setup and perform are never separate destinations,
//  so the AR session (and every placed item) survives the switch.

import SwiftUI

extension LaunchScreen {
    static let stage: LaunchScreen = "stage"
    static let perform: LaunchScreen = "perform"
    /// The scene with one sample item placed and its edit steps open.
    static let cueEditor: LaunchScreen = "cue-editor"
    /// The stage with sample items and the Cues list open.
    static let cues: LaunchScreen = "cues"
    /// Perform, frozen on "Starting the recording" (ReplayKit asking for consent).
    static let performStarting: LaunchScreen = "perform-starting"
    /// Perform, on the finished screen with a sample video (the Simulator can't record a real one).
    static let performFinished: LaunchScreen = "perform-finished"
    /// The scene with sample items, ready to add more or perform.
    static let scene: LaunchScreen = "scene"
    /// The add flow at each of its four steps.
    static let addWhat: LaunchScreen = "add-what"
    static let addWhere: LaunchScreen = "add-where"
    static let addAction: LaunchScreen = "add-action"
    static let addTrigger: LaunchScreen = "add-trigger"
    /// Perform, frozen on "Switching to the front camera".
    static let performSwitching: LaunchScreen = "perform-switching"
}

/// The three stages of the app, in order: make the scene, add to it, perform.
enum AppStage: Equatable {
    case makeScene
    case scene
    case perform
}

struct StageScreen: View {
    @Environment(StageStore.self) private var store
    @State private var stage: AppStage = .makeScene
    @State private var performPhase: PerformOverlay.Phase = .ready
    @Environment(WatchLink.self) private var watch
    /// Set when the Watch's Start opened Perform from the scene, so the take begins without a tap here.
    @State private var startedFromWatch = false
    @State private var flow: ItemFlow?

    var body: some View {
        ZStack {
            StageView(store: store)
                .ignoresSafeArea()

            switch stage {
            case .perform:
                PerformOverlay(initialPhase: performPhase, startOnAppear: startedFromWatch) {
                    stage = .scene
                    performPhase = .ready
                    startedFromWatch = false
                }
                    .transition(.opacity)
            case .makeScene, .scene:
                SetupOverlay(
                    step: stage == .makeScene ? .makeScene : .scene,
                    isSheetOpen: flow != nil,
                    finishScene: { stage = .scene; flow = .add },
                    addMore: { flow = .add },
                    edit: { flow = .edit($0) },
                    perform: { flow = nil; stage = .perform }
                )
                .transition(.opacity)
            }

            CameraAccessNotice()
        }
        .animation(Tokens.Motion.curve(), value: stage)
        .sheet(item: $flow, onDismiss: { store.selection = nil }) { _ in
            ItemFlowSheet(flow: $flow)
        }
        .onChange(of: store.selection) { _, id in
            // The person tapped an item in the room: open its steps to edit it.
            if let id, flow == nil, stage == .scene, let item = store.item(id) { flow = .edit(item) }
        }
        .onChange(of: watch.performStartRequests) { _, _ in
            // Start recording from the Watch while the scene is showing: open Perform and begin the take.
            guard stage == .scene, flow == nil, !store.items.isEmpty else { return }
            startedFromWatch = true
            stage = .perform
        }
        .renderSignal(.stage)
        .renderSignal(.scene)
        .renderSignal(.addWhat)
        .renderSignal(.addWhere)
        .renderSignal(.addAction)
        .renderSignal(.addTrigger)
        .renderSignal(.perform)
        .renderSignal(.cueEditor)
        .renderSignal(.cues)
        .renderSignal(.performStarting)
        .renderSignal(.performFinished)
        .renderSignal(.performSwitching)
        .task { openRequestedScreen() }
    }

    /// Debug routes for ./scripts/check.sh. Each fakes a mapped room, since the Simulator has no camera.
    private func openRequestedScreen() {
        let requested = LaunchScreen.requested
        switch requested {
        case .perform?:
            stage = .perform
        case .performStarting?:
            performPhase = .starting
            stage = .perform
        case .performSwitching?:
            performPhase = .switching("Switching to the front camera. Keep the phone still.")
            stage = .perform
        case .performFinished?:
            performPhase = .finished(URL.temporaryDirectory.appending(path: "Sample magic trick.mp4"))
            stage = .perform
        case .scene?, .cues?, .cueEditor?, .addWhat?, .addWhere?, .addAction?, .addTrigger?:
            // Let the stage attach its renderer first.
            DispatchQueue.main.async {
                store.scan = .ready
                stage = .scene
                switch requested {
                case .addWhat?: flow = .add
                case .addWhere?:
                    store.canPlace = true
                    flow = ItemFlow(step: .place, kind: .topHat)
                case .addAction?, .addTrigger?:
                    if let hat = store.add(.topHat) {
                        flow = ItemFlow(step: requested == .addAction ? .action : .trigger, kind: .topHat, itemID: hat.id)
                    }
                case .cueEditor?:
                    if let hat = store.add(.topHat) { store.selection = nil; flow = .edit(hat) }
                default:
                    if let hat = store.add(.topHat), var ball = store.add(.crystalBall) {
                        ball.start = .follows(hat.id, delay: 0.5)
                        store.update(ball)
                    }
                    store.add(.curtain)
                    store.selection = nil
                }
            }
        default:
            break
        }
    }
}

#Preview {
    StageScreen()
        .environment(StageStore())
        .environment(WatchLink())
        .environment(HeadLink())
        .appRoot()
}
