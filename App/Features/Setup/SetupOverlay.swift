//  SetupOverlay.swift
//  The controls over the live stage before a performance, in two states:
//    Make scene: coach the person to move the phone round their stage until the room is mapped, then Finish.
//    Scene: what is placed (tap to edit), and two clear choices, Add more and Perform (the red record control).
//  Remotes sit in a slim strip at the top; the controls sit at the bottom edge, or in a trailing column in
//  landscape, so the middle of the stage (where the reticle is) stays clear.

import SwiftUI

enum SetupStep: Equatable {
    case makeScene
    case scene
}

struct SetupOverlay: View {
    let step: SetupStep
    /// True while the add flow's sheet is up: the test control steps aside so nothing competes with it.
    var isSheetOpen = false
    let finishScene: () -> Void
    let addMore: () -> Void
    let edit: (StageItem) -> Void
    let perform: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// The system's scheme, read outside the dark camera chrome, so primary buttons match the sheets.
    @Environment(\.colorScheme) private var systemScheme
    @State private var showsTests = false
    /// The camera being switched to, while the switch panel replaces the controls.
    @State private var cameraTarget: StageCamera?
    @State private var cameraError: String?
    @Environment(StageStore.self) private var store

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                HStack(alignment: .top, spacing: Tokens.Space.md) {
                    strip.fixedSize()
                    Spacer(minLength: 0)
                    ScrollView(.vertical) { controls }
                        .scrollIndicators(.hidden)
                        .defaultScrollAnchor(.bottom)
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(width: Layout.sidePanelWidth)
                }
            } else {
                VStack(spacing: Tokens.Space.sm) {
                    strip
                    Spacer(minLength: Tokens.Space.lg)
                    controls
                }
                .frame(maxWidth: Layout.trayMaxWidth)
            }
        }
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
        .cameraChrome()
        .animation(Tokens.Motion.curve(), value: showsTests)
        .animation(Tokens.Motion.curve(), value: cameraTarget)
        .animation(Tokens.Motion.curve(), value: cameraError)
    }

    private var strip: some View {
        HStack(spacing: Tokens.Space.sm) {
            HStack(spacing: Tokens.Space.md) {
                WatchIndicator()
                AirPodsIndicator()
            }
            .padding(.horizontal, Tokens.Space.md)
            .cameraPanel(Capsule())
            Spacer(minLength: 0)
            if step == .scene, cameraTarget == nil {
                LiveCameraButton(compact: true) {
                    cameraError = nil
                    cameraTarget = store.camera == .back ? .front : .back
                }
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch step {
        case .makeScene:
            MakeScenePanel(finish: finishScene, buttonScheme: systemScheme)
        case .scene:
            if let cameraTarget {
                CameraSwitchPanel(target: cameraTarget, finished: { error in
                    cameraError = error?.message
                    self.cameraTarget = nil
                }, cancel: { self.cameraTarget = nil })
            } else {
                VStack(spacing: Tokens.Space.sm) {
                    if let cameraError {
                        Label(cameraError, systemImage: "exclamationmark.triangle")
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Tokens.Space.md)
                            .padding(.vertical, Tokens.Space.sm)
                            .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
                            .onTapGesture { self.cameraError = nil }
                    }
                    if store.camera == .front, !store.items.filter({ !$0.kind.isBackdrop }).isEmpty {
                        Label("On the front camera, objects can be hidden behind you until they are triggered.",
                              systemImage: "person.crop.square")
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Tokens.Space.md)
                            .padding(.vertical, Tokens.Space.sm)
                            .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
                    }
                    GestureReadout()
                    if showsTests { TestTriggers() }
                    ScenePanel(showsTests: $showsTests, addMore: addMore, edit: edit, perform: perform)
                }
            }
        }
    }
}

// MARK: Make scene

private struct MakeScenePanel: View {
    let finish: () -> Void
    let buttonScheme: ColorScheme
    @Environment(StageStore.self) private var store
    @State private var patienceOver = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            HStack(spacing: Tokens.Space.sm) {
                if store.scan == .ready {
                    Image(systemName: "checkmark.circle.fill")
                        .font(Tokens.Typo.title)
                        .foregroundStyle(Tokens.Palette.positive)
                        .accessibilityHidden(true)
                } else {
                    ProgressView().accessibilityHidden(true)
                }
                Text(Self.words(store.scan))
                    .font(Tokens.Typo.title)
                    .foregroundStyle(Tokens.Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            ScanMeter(scan: store.scan)
            Text(store.scan == .ready
                 ? "Your stage is mapped. Finish to add objects and backgrounds."
                 : "Sweep the camera slowly across the floor and any tables where your props will go.")
                .font(Tokens.Typo.body)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)

            Button("Finish scene") { finish() }
                .primaryAction()
                // Same dark-polarity primary as the add sheet and Perform.
                .disabled(store.scan != .ready)
                .accessibilityHint(store.scan == .ready ? "Goes on to adding objects and backgrounds"
                                   : "Available once the scene is ready")
            if store.scan != .ready, patienceOver {
                Button("Continue anyway") { finish() }
                    .font(Tokens.Typo.headline)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch)
                    .accessibilityHint("Placing may be less accurate until the room is mapped")
            }
        }
        .padding(Tokens.Space.md)
        .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
        .animation(Tokens.Motion.curve(), value: store.scan)
        .animation(Tokens.Motion.curve(), value: patienceOver)
        .sensoryFeedback(Tokens.Haptic.success, trigger: store.scan == .ready)
        .task {
            try? await Task.sleep(for: .seconds(Layout.scanPatience))
            patienceOver = true
        }
    }

    static func words(_ scan: StageScan) -> String {
        switch scan {
        case .starting: "Starting the camera"
        case .moreNeeded: "Move the phone slowly around your stage"
        case .ready: "Scene ready"
        }
    }
}

/// Three bars for the three scan states, filled up to the current one; the words above say the same.
private struct ScanMeter: View {
    let scan: StageScan
    @Environment(\.kitAccent) private var accent

    var body: some View {
        let level = switch scan { case .starting: 1; case .moreNeeded: 2; case .ready: 3 }
        HStack(spacing: Tokens.Space.xxs) {
            ForEach(1...3, id: \.self) { bar in
                Capsule()
                    .fill(bar <= level ? (scan == .ready ? Tokens.Palette.positive : accent.fill) : Tokens.Palette.line)
                    .frame(height: Layout.stepBar)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Scene

private struct ScenePanel: View {
    @Binding var showsTests: Bool
    let addMore: () -> Void
    let edit: (StageItem) -> Void
    let perform: () -> Void
    @Environment(StageStore.self) private var store

    var body: some View {
        VStack(spacing: Tokens.Space.sm) {
            if store.items.isEmpty {
                Text("Your scene is empty. Add an object or a background.")
                    .font(Tokens.Typo.body)
                    .foregroundStyle(Tokens.Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Tokens.Space.md)
                    .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Space.xs) {
                        ForEach(store.items) { item in
                            ItemChip(item: item) { edit(item) }
                        }
                    }
                }
                .scrollClipDisabled()
            }

            HStack(spacing: Tokens.Space.sm) {
                SecondaryCapsule(title: store.items.isEmpty ? "Add" : "Add more", symbol: "plus") { addMore() }
                    .accessibilityHint("Adds an object or a background to your scene")
                Spacer(minLength: 0)
                SecondaryCapsule(title: "Test", symbol: showsTests ? "hand.tap.fill" : "hand.tap") { showsTests.toggle() }
                    .accessibilityLabel(showsTests ? "Hide test triggers" : "Show test triggers")
                    .accessibilityHint("On-screen stand-ins for the Watch and AirPods gestures")
                    .accessibilityAddTraits(showsTests ? .isSelected : [])
            }

            PerformButton(isEnabled: !store.items.isEmpty, action: perform)
        }
    }
}

/// The scene's way into Perform: a labelled red button (the red is kept for recording), full width at the
/// bottom edge, so it is never mistaken for the shutter that starts a take.
private struct PerformButton: View {
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(isEnabled ? "Perform" : "Add something to perform", systemImage: "record.circle")
                .font(Tokens.Typo.headline)
                .foregroundStyle(isEnabled ? Tokens.Palette.ink : Tokens.Palette.ink2)
                .frame(maxWidth: .infinity, minHeight: Layout.performHeight)
                .background(isEnabled ? Tokens.Palette.record : Tokens.Palette.ink3.opacity(Layout.chromeScrim),
                            in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityHint(isEnabled ? "Choose a camera, then record" : "Add an object or a background first")
    }
}

/// A placed item: symbol, name and its rule in words. Tap to edit.
private struct ItemChip: View {
    let item: StageItem
    let action: () -> Void
    @Environment(StageStore.self) private var store

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.xs) {
                PropPicture(kind: item.kind, symbolFont: Tokens.Typo.headline)
                    .frame(width: Layout.propChip, height: Layout.propChip)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name).font(Tokens.Typo.subhead).fontWeight(.semibold)
                    Text(CueWords.rule(for: item, in: store)).font(Tokens.Typo.eyebrow)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
                .fixedSize()
            }
            .foregroundStyle(Tokens.Palette.ink)
            .padding(.horizontal, Tokens.Space.sm)
            .frame(minHeight: Tokens.Space.touch + Tokens.Space.xs)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .cameraPanel(Capsule())
        .accessibilityLabel("\(item.name), \(CueWords.rule(for: item, in: store))")
        .accessibilityHint("Edits its action and trigger")
    }
}

// MARK: Remotes in words

/// Plain words for the Watch connection. Refreshes every second, because "live" goes stale with time.
struct WatchStatusChip: View {
    @Environment(WatchLink.self) private var watch

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let status = watch.status(at: context.date)
            Label(Self.text(status), systemImage: Self.symbol(status))
                .font(Tokens.Typo.caption)
                .foregroundStyle(.primary)
                .padding(.horizontal, Tokens.Space.sm)
                .frame(minHeight: Tokens.Space.touch)
                .cameraPanel(Capsule())
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Watch: \(Self.text(status))")
        }
    }

    static func text(_ status: WatchLink.Status) -> String {
        switch status {
        case .live: "Watch connected"
        case .waiting: "Open the Watch app"
        case .notPaired: "No Watch paired"
        case .appNotInstalled: "Watch app not installed"
        case .unsupported: "No Watch on this device"
        case .demo: "Watch demo data"
        }
    }

    static func symbol(_ status: WatchLink.Status) -> String {
        switch status {
        case .live: "applewatch.radiowaves.left.and.right"
        case .waiting: "applewatch"
        case .notPaired, .appNotInstalled, .unsupported: "applewatch.slash"
        case .demo: "applewatch.watchface"
        }
    }
}

// MARK: Test triggers

/// The last gesture heard, saying whether it came from the Watch, the AirPods or a test button.
private struct GestureReadout: View {
    @Environment(StageStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flash: (text: String, symbol: String)?
    @State private var flashTask: Task<Void, Never>?

    var body: some View {
        Group {
            if let flash {
                Label(flash.text, systemImage: flash.symbol)
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink)
                    .padding(.horizontal, Tokens.Space.sm)
                    .padding(.vertical, Tokens.Space.xs)
                    .cameraPanel(Capsule())
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion), value: flash?.text)
        .sensoryFeedback(Tokens.Haptic.select, trigger: store.lastGesture)
        .onChange(of: store.lastGesture) { _, stamp in
            guard let stamp else { return }
            let source = TestTriggers.pending ? "Test" : (stamp.gesture.needsAirPods ? "From AirPods" : "From Watch")
            TestTriggers.pending = false
            flash = ("\(source): \(stamp.gesture.title)", stamp.gesture.symbol)
            flashTask?.cancel()
            flashTask = Task {
                try? await Task.sleep(for: .seconds(Layout.gestureFlash))
                if !Task.isCancelled { flash = nil }
            }
        }
    }
}

/// On-screen stand-ins for the five gestures, so cues can be rehearsed without the Watch or AirPods and in
/// the Simulator. Folded away behind the Test control until asked for.
private struct TestTriggers: View {
    /// Set just before a test button fires, so the readout can say "Test" rather than "From Watch".
    @MainActor static var pending = false
    @Environment(StageStore.self) private var store

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Tokens.Space.xs) {
                ForEach(WristGesture.triggers) { gesture in
                    Button {
                        Self.pending = true
                        store.handle(gesture)
                    } label: {
                        VStack(spacing: Tokens.Space.xxs) {
                            Image(systemName: gesture.symbol).font(Tokens.Typo.subhead)
                            Text(shortTitle(gesture)).font(Tokens.Typo.eyebrow).fixedSize()
                        }
                        .foregroundStyle(Tokens.Palette.ink)
                        .frame(minWidth: Tokens.Space.touch + Tokens.Space.md, minHeight: Tokens.Space.touch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Test \(gesture.title)")
                    .accessibilityHint("On-screen test button. Does what the real gesture does.")
                }
            }
            .padding(.horizontal, Tokens.Space.sm)
            .padding(.vertical, Tokens.Space.xxs)
        }
        .scrollIndicators(.hidden)
        .cameraPanel(RoundedRectangle(cornerRadius: Tokens.Radius.glass))
        .transition(.opacity)
    }

    private func shortTitle(_ gesture: WristGesture) -> String {
        switch gesture {
        case .raise: "Raise"
        case .turn: "Turn"
        case .tap: "Tap"
        case .nod: "Nod"
        case .shake: "Shake"
        case .flick: "Flick"
        case .wristMove: "Wrist move"
        case .headMove: "Head move"
        }
    }
}
