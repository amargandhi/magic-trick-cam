//  SetupOverlay.swift
//  The setup controls over the live stage: Watch status and Perform at the top; test triggers, the tray and
//  Place at the bottom. The centre stays clear: the stage is the content.

import SwiftUI

struct SetupOverlay: View {
    @Binding var sheet: SetupSheet?
    let perform: () -> Void

    @Environment(StageStore.self) private var store
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// Held here, not in `Tray`: portrait and landscape build separate trays, so a rotation would reset them.
    @State private var showsBackdrops = false
    @State private var kind: ItemKind = .topHat

    var body: some View {
        if verticalSizeClass == .compact {
            // Landscape on a phone: the controls go in a column at the trailing edge, so the middle of the
            // stage (where the reticle is) stays clear.
            HStack(alignment: .top, spacing: Tokens.Space.md) {
                StatusChips()
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: Tokens.Space.xs) {
                    PerformButton(perform: perform)
                    Spacer(minLength: 0)
                    TestTriggers()
                    Tray(showsBackdrops: $showsBackdrops, kind: $kind, showCues: { sheet = .cues })
                }
                .frame(width: Layout.sidePanelWidth)
            }
            .padding(.horizontal, Tokens.Space.md)
            .padding(.vertical, Tokens.Space.xs)
        } else {
            VStack(spacing: Tokens.Space.sm) {
                TopBar(perform: perform)
                Spacer(minLength: Tokens.Space.lg)
                TestTriggers()
                Tray(showsBackdrops: $showsBackdrops, kind: $kind, showCues: { sheet = .cues })
            }
            .frame(maxWidth: Layout.trayMaxWidth)
            .padding(.horizontal, Tokens.Space.md)
            .padding(.vertical, Tokens.Space.xs)
        }
    }
}

// MARK: Top bar

private struct TopBar: View {
    let perform: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.sm) {
            StatusChips()
            Spacer(minLength: 0)
            PerformButton(perform: perform)
        }
    }
}

/// The two remotes, one under the other.
private struct StatusChips: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            WatchStatusChip()
            AirPodsStatusChip()
        }
    }
}

private struct PerformButton: View {
    let perform: () -> Void
    @Environment(StageStore.self) private var store

    var body: some View {
            VStack(alignment: .trailing, spacing: Tokens.Space.xxs) {
                Button(action: perform) {
                    Label("Perform", systemImage: "video")
                        .font(Tokens.Typo.headline)
                        .frame(minHeight: Tokens.Space.touch)
                }
                .buttonStyle(.glass)
                .tint(.primary)
                .disabled(store.items.isEmpty)
                .accessibilityHint(store.items.isEmpty ? "Place an item first" : "Hides the controls and gets ready to record")
                if store.items.isEmpty {
                    Text("Place an item first")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Tokens.Space.xs)
                        .padding(.vertical, Tokens.Space.xxs)
                        .glassEffect()
                        .accessibilityHidden(true)
                }
            }
    }
}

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

/// On-screen stand-ins for the three wrist gestures, so cues can be rehearsed without the Watch and in the
/// Simulator. Also flashes the last gesture heard, saying whether it came from the Watch or a test button.
private struct TestTriggers: View {
    @Environment(StageStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pendingTest = false
    @State private var flash: (text: String, symbol: String)?
    @State private var flashTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: Tokens.Space.xs) {
            if let flash {
                Label(flash.text, systemImage: flash.symbol)
                    .font(Tokens.Typo.caption)
                    .padding(.horizontal, Tokens.Space.sm)
                    .padding(.vertical, Tokens.Space.xs)
                    .glassEffect()
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            // Five triggers don't fit one row on a narrow phone, so the row scrolls sideways and never wraps.
            ScrollView(.horizontal) {
                HStack(spacing: Tokens.Space.sm) {
                    Text("Test")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    ForEach(WristGesture.triggers) { gesture in
                        Button {
                            pendingTest = true
                            store.handle(gesture)
                        } label: {
                            Label(shortTitle(gesture), systemImage: gesture.symbol)
                                .font(Tokens.Typo.caption)
                                .lineLimit(1)
                                .fixedSize()
                                .frame(minWidth: Tokens.Space.touch, minHeight: Tokens.Space.touch)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Test \(gesture.title)")
                        .accessibilityHint("On-screen test button. Does what the real gesture does.")
                    }
                }
                .padding(.horizontal, Tokens.Space.md)
            }
            .scrollIndicators(.hidden)
            .glassEffect()
        }
        .animation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion), value: flash?.text)
        .sensoryFeedback(Tokens.Haptic.select, trigger: store.lastGesture)
        .onChange(of: store.lastGesture) { _, stamp in
            guard let stamp else { return }
            let source = pendingTest ? "Test" : (stamp.gesture.needsAirPods ? "From AirPods" : "From Watch")
            pendingTest = false
            flash = ("\(source): \(stamp.gesture.title)", stamp.gesture.symbol)
            flashTask?.cancel()
            flashTask = Task {
                try? await Task.sleep(for: .seconds(Layout.gestureFlash))
                if !Task.isCancelled { flash = nil }
            }
        }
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

// MARK: Tray

private struct Tray: View {
    @Binding var showsBackdrops: Bool
    @Binding var kind: ItemKind
    let showCues: () -> Void
    @Environment(StageStore.self) private var store
    @State private var placed = 0

    var body: some View {
        VStack(spacing: Tokens.Space.sm) {
            VStack(spacing: Tokens.Space.sm) {
                Picker("Kind", selection: $showsBackdrops) {
                    Text("Objects").tag(false)
                    Text("Backgrounds").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: showsBackdrops) { _, backdrops in
                    kind = backdrops ? ItemKind.backdrops[0] : ItemKind.objects[0]
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Space.xxs) {
                        ForEach(showsBackdrops ? ItemKind.backdrops : ItemKind.objects) { choice in
                            ChoiceButton(kind: choice, isSelected: choice == kind) { kind = choice }
                        }
                    }
                }
                .sensoryFeedback(Tokens.Haptic.select, trigger: kind)
            }
            .padding(Tokens.Space.sm)
            .glassEffect(in: RoundedRectangle(cornerRadius: Tokens.Radius.glass))

            HStack(spacing: Tokens.Space.sm) {
                Button(action: showCues) {
                    Label("Cues \(store.items.count)", systemImage: "list.bullet")
                        .font(Tokens.Typo.headline)
                        .monospacedDigit()
                        .frame(minHeight: Tokens.Space.touch)
                }
                .buttonStyle(.glass)
                .tint(.primary)
                .accessibilityLabel("Cues, \(store.items.count) \(store.items.count == 1 ? "item" : "items")")

                Button {
                    if store.add(kind) != nil { placed += 1 }
                } label: {
                    Text(kind.isBackdrop ? "Add \(kind.title.lowercased())"
                         : store.canPlace ? "Place \(kind.title.lowercased())" : "Aim at a surface")
                }
                .primaryAction()
                .disabled(!kind.isBackdrop && !store.canPlace)
                .sensoryFeedback(Tokens.Haptic.success, trigger: placed)
                .accessibilityHint(kind.isBackdrop ? "Fills the frame behind you, like a video-call background"
                                   : store.canPlace ? "Puts it where the reticle is" : "Point the camera at a floor or table")
            }
        }
    }
}

private struct ChoiceButton: View {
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
                Text(kind.title)
                    .font(Tokens.Typo.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(accent.fill) : AnyShapeStyle(.primary))
            .frame(width: Layout.trayChoiceWidth)
            .frame(minHeight: Tokens.Space.touch)
            .padding(.vertical, Tokens.Space.xs)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: Tokens.Radius.control)
                        .stroke(accent.fill, lineWidth: Tokens.Stroke.selected)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
