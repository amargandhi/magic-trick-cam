//  SetupOverlay.swift
//  The setup controls over the live stage, laid out like a pro camera app: a slim status strip at the top
//  (remotes, cue count, which camera will perform) and the controls at the bottom edge (Objects or
//  Backgrounds, the prop strip, Place, and the red record button that enters Perform). The centre stays clear:
//  the stage is the content. In landscape the controls move to a column at the trailing edge.

import SwiftUI

struct SetupOverlay: View {
    @Binding var sheet: SetupSheet?
    let perform: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// Held here, not in the controls: portrait and landscape build separate views, so a rotation would reset them.
    @State private var showsBackdrops = false
    @State private var kind: ItemKind = .topHat
    @State private var showsTests = false

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                // Landscape on a phone: the status strip top-leading, the controls in a trailing column.
                HStack(alignment: .top, spacing: Tokens.Space.md) {
                    StatusStrip(showCues: { sheet = .cues })
                        .fixedSize()
                    Spacer(minLength: 0)
                    ScrollView(.vertical) {
                        controls
                    }
                    .scrollIndicators(.hidden)
                    .defaultScrollAnchor(.bottom)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(width: Layout.sidePanelWidth)
                }
                .padding(.horizontal, Tokens.Space.md)
                .padding(.vertical, Tokens.Space.xs)
            } else {
                VStack(spacing: Tokens.Space.sm) {
                    StatusStrip(showCues: { sheet = .cues })
                    Spacer(minLength: Tokens.Space.lg)
                    controls
                }
                .frame(maxWidth: Layout.trayMaxWidth)
                .padding(.horizontal, Tokens.Space.md)
                .padding(.vertical, Tokens.Space.xs)
            }
        }
        .cameraChrome()
    }

    private var controls: some View {
        VStack(spacing: Tokens.Space.sm) {
            GestureReadout()
            if showsTests { TestTriggers() }
            ControlPanel(showsBackdrops: $showsBackdrops, kind: $kind, showsTests: $showsTests, perform: perform)
        }
    }
}

// MARK: Status strip

/// Remotes on the leading side; the cue count and the performing camera on the trailing side.
private struct StatusStrip: View {
    let showCues: () -> Void
    @Environment(StageStore.self) private var store
    @AppStorage(Layout.performCameraKey) private var performCamera: StageCamera = .back
    @State private var flipNote: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: Tokens.Space.xs) {
            HStack(spacing: Tokens.Space.sm) {
                HStack(spacing: Tokens.Space.md) {
                    WatchIndicator()
                    AirPodsIndicator()
                }
                .padding(.horizontal, Tokens.Space.md)
                .glassEffect(in: Capsule())

                Spacer(minLength: 0)

                Button(action: showCues) {
                    HStack(spacing: Tokens.Space.xxs) {
                        Image(systemName: "list.bullet")
                        Text("\(store.items.count)").font(Tokens.Typo.dataSmall)
                    }
                    .font(Tokens.Typo.subhead)
                    .foregroundStyle(Tokens.Palette.ink)
                    .padding(.horizontal, Tokens.Space.sm)
                    .frame(minWidth: Tokens.Space.touch, minHeight: Tokens.Space.touch)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glassEffect(in: Capsule())
                .accessibilityLabel("Cues, \(store.items.count) \(store.items.count == 1 ? "item" : "items")")

                Button(action: flip) {
                    HStack(spacing: Tokens.Space.xxs) {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                        Text(performCamera.title).font(Tokens.Typo.eyebrow).fixedSize()
                    }
                    .font(Tokens.Typo.subhead)
                    .foregroundStyle(Tokens.Palette.ink)
                    .padding(.horizontal, Tokens.Space.sm)
                    .frame(minWidth: Tokens.Space.touch, minHeight: Tokens.Space.touch)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glassEffect(in: Capsule())
                .sensoryFeedback(Tokens.Haptic.select, trigger: performCamera)
                .accessibilityLabel("Perform with the \(performCamera.title.lowercased()) camera")
                .accessibilityHint("Switches between the back and front camera for the performance")
            }

            if let flipNote {
                Text(flipNote)
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Tokens.Space.sm)
                    .padding(.vertical, Tokens.Space.xs)
                    .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
                    .transition(.opacity)
            }
        }
        .animation(Tokens.Motion.curve(), value: flipNote)
        .onAppear {
            if !store.supportsFrontCamera { performCamera = .back }
        }
    }

    private func flip() {
        guard store.supportsFrontCamera else {
            performCamera = .back
            flipNote = CameraSwitchError.unsupported.message
            Task {
                try? await Task.sleep(for: .seconds(Layout.gestureFlash * 2))
                flipNote = nil
            }
            return
        }
        performCamera = performCamera == .back ? .front : .back
    }
}

// MARK: Bottom controls

private struct ControlPanel: View {
    @Binding var showsBackdrops: Bool
    @Binding var kind: ItemKind
    @Binding var showsTests: Bool
    let perform: () -> Void
    @Environment(StageStore.self) private var store
    @Environment(\.kitAccent) private var accent
    @State private var placed = 0

    var body: some View {
        VStack(spacing: Tokens.Space.sm) {
            // The choices are the one glass panel; Place and the record row float under it.
            VStack(spacing: Tokens.Space.xxs) {
                modeSwitch
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Space.xs) {
                        ForEach(showsBackdrops ? ItemKind.backdrops : ItemKind.objects) { choice in
                            PropTile(kind: choice, isSelected: choice == kind) { kind = choice }
                        }
                    }
                    .padding(.horizontal, Tokens.Space.sm)
                }
                .sensoryFeedback(Tokens.Haptic.select, trigger: kind)
            }
            .padding(.bottom, Tokens.Space.sm)
            .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))

            Button {
                if store.add(kind) != nil { placed += 1 }
            } label: {
                Label(placeTitle, systemImage: kind.isBackdrop ? "plus" : store.canPlace ? "plus.viewfinder" : "viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .primaryAction()
            .disabled(!kind.isBackdrop && !store.canPlace)
            .sensoryFeedback(Tokens.Haptic.success, trigger: placed)
            .accessibilityHint(kind.isBackdrop ? "Fills the frame behind you, like a video-call background"
                               : store.canPlace ? "Puts it where the reticle is" : "Point the camera at a floor or table")

            shutterRow
        }
    }

    private var placeTitle: String {
        if kind.isBackdrop { return "Add \(kind.title.lowercased())" }
        return store.canPlace ? "Place \(kind.title.lowercased())" : "Aim at a floor or table"
    }

    /// Two text modes, like a camera's Photo and Video: the selected one in the accent and bold.
    private var modeSwitch: some View {
        HStack(spacing: Tokens.Space.lg) {
            modeButton("Objects", backdrops: false)
            modeButton("Backgrounds", backdrops: true)
        }
        .frame(maxWidth: .infinity)
        .onChange(of: showsBackdrops) { _, backdrops in
            kind = backdrops ? ItemKind.backdrops[0] : ItemKind.objects[0]
        }
    }

    private func modeButton(_ title: String, backdrops: Bool) -> some View {
        let isOn = showsBackdrops == backdrops
        return Button { showsBackdrops = backdrops } label: {
            Text(title)
                .font(Tokens.Typo.subhead)
                .fontWeight(isOn ? .semibold : .regular)
                .foregroundStyle(isOn ? AnyShapeStyle(accent.fill) : AnyShapeStyle(Tokens.Palette.ink2))
                .frame(minHeight: Tokens.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Test on the left, the red record button in the middle, and why it is off (if it is) on the right.
    private var shutterRow: some View {
        HStack(spacing: Tokens.Space.sm) {
            Button { showsTests.toggle() } label: {
                Label("Test", systemImage: showsTests ? "hand.tap.fill" : "hand.tap")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(showsTests ? AnyShapeStyle(accent.fill) : AnyShapeStyle(Tokens.Palette.ink))
                    .padding(.horizontal, Tokens.Space.sm)
                    .frame(minHeight: Tokens.Space.touch)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassEffect(in: Capsule())
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(showsTests ? "Hide test triggers" : "Show test triggers")
            .accessibilityHint("On-screen stand-ins for the Watch and AirPods gestures")

            RecordButton(
                label: "Perform",
                hint: store.items.isEmpty ? "Place something first" : "Hides the controls and gets ready to record",
                isEnabled: !store.items.isEmpty,
                action: perform
            )

            Group {
                if store.items.isEmpty {
                    Text("Place something first")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Tokens.Space.sm)
                        .padding(.vertical, Tokens.Space.xs)
                        .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// A prop: a large symbol tile with its name under it. Selected: accent symbol and an accent ring.
private struct PropTile: View {
    let kind: ItemKind
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.kitAccent) private var accent

    var body: some View {
        Button(action: action) {
            VStack(spacing: Tokens.Space.xxs) {
                Image(systemName: kind.symbol)
                    .font(Tokens.Typo.title)
                    .symbolVariant(isSelected ? .fill : .none)
                    .foregroundStyle(isSelected ? AnyShapeStyle(accent.fill) : AnyShapeStyle(Tokens.Palette.ink))
                    .frame(width: Layout.propTile, height: Layout.propTile)
                    .background(Tokens.Palette.soft.opacity(isSelected ? 1 : 0.5), in: RoundedRectangle(cornerRadius: Tokens.Radius.glass / 2))
                    .overlay {
                        RoundedRectangle(cornerRadius: Tokens.Radius.glass / 2)
                            .strokeBorder(isSelected ? accent.fill : Color.clear, lineWidth: Tokens.Stroke.selected * 2)
                    }
                Text(kind.title)
                    .font(Tokens.Typo.eyebrow)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? Tokens.Palette.ink : Tokens.Palette.ink2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: Layout.trayChoiceWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                .glassEffect()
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
                    .glassEffect()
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
        .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))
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
