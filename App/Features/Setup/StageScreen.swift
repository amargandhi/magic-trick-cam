//  StageScreen.swift
//  The app's one root screen: a single StageView, full-bleed, for the whole app run, with either the setup
//  controls or the perform controls layered over it. Setup and perform are never separate destinations,
//  so the AR session (and every placed item) survives the switch.

import SwiftUI

extension LaunchScreen {
    static let stage: LaunchScreen = "stage"
    static let perform: LaunchScreen = "perform"
    /// The stage with one sample item placed and its cue editor open.
    static let cueEditor: LaunchScreen = "cue-editor"
    /// The stage with sample items and the Cues list open.
    static let cues: LaunchScreen = "cues"
    /// Perform, frozen on "Starting the recording" (ReplayKit asking for consent).
    static let performStarting: LaunchScreen = "perform-starting"
    /// Perform, on the finished screen with a sample video (the Simulator can't record a real one).
    static let performFinished: LaunchScreen = "perform-finished"
    /// Perform, frozen on "Switching to the front camera".
    static let performSwitching: LaunchScreen = "perform-switching"
}

/// Which sheet is up over the setup controls.
enum SetupSheet: Identifiable, Equatable {
    case cues
    case editor(UUID)

    var id: String {
        switch self {
        case .cues: "cues"
        case .editor(let id): id.uuidString
        }
    }
}

struct StageScreen: View {
    @Environment(StageStore.self) private var store
    @State private var performing = false
    @State private var performPhase: PerformOverlay.Phase = .ready
    @State private var sheet: SetupSheet?

    var body: some View {
        ZStack {
            StageView(store: store)
                .ignoresSafeArea()

            if performing {
                PerformOverlay(initialPhase: performPhase) { performing = false; performPhase = .ready }
                    .transition(.opacity)
            } else {
                SetupOverlay(sheet: $sheet, perform: { performing = true })
                    .transition(.opacity)
            }

            CameraAccessNotice()
        }
        .animation(Tokens.Motion.curve(), value: performing)
        .sheet(item: $sheet, onDismiss: { store.selection = nil }) { sheet in
            switch sheet {
            case .cues: CuesSheet()
            case .editor(let id):
                NavigationStack {
                    CueEditor(itemID: id)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { self.sheet = nil }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
                // Opaque, so the camera chrome and the stage never bleed through the chips.
                .presentationBackground(Tokens.Palette.sheet)
            }
        }
        .onChange(of: store.selection) { _, id in
            // The person tapped an item in the room, or just placed one: open its editor.
            if let id, sheet == nil, !performing { sheet = .editor(id) }
        }
        .renderSignal(.stage)
        .renderSignal(.perform)
        .renderSignal(.cueEditor)
        .renderSignal(.cues)
        .renderSignal(.performStarting)
        .renderSignal(.performFinished)
        .renderSignal(.performSwitching)
        .task { openRequestedScreen() }
    }

    /// Debug routes for ./scripts/check.sh.
    private func openRequestedScreen() {
        switch LaunchScreen.requested {
        case .perform?:
            performing = true
        case .performStarting?:
            performPhase = .starting
            performing = true
        case .performSwitching?:
            performPhase = .switching("Switching to the front camera. Keep the phone still.")
            performing = true
        case .performFinished?:
            performPhase = .finished(URL.temporaryDirectory.appending(path: "Sample magic trick.mp4"))
            performing = true
        case .cueEditor?:
            // Let the stage attach its renderer first.
            DispatchQueue.main.async { store.add(.topHat) }
        case .cues?:
            DispatchQueue.main.async {
                if let hat = store.add(.topHat), var ball = store.add(.crystalBall) {
                    ball.start = .follows(hat.id, delay: 0.5)
                    store.update(ball)
                }
                store.add(.curtain)
                store.selection = nil
                sheet = .cues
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
