//  ItemFlow.swift
//  Adding to the scene, as one guided flow in a sheet over the live stage: What, Where, Action, Trigger.
//  Backgrounds and worn accessories skip Where and Action. Tapping an item opens
//  the same sheet at Action (or Trigger) to edit it, with Try it and Delete. The sheet lets the stage behind
//  it stay live and touchable, and shrinks on Where so the reticle is in view.

import SwiftUI

/// Where the add flow is, held by the stage screen.
struct ItemFlow: Identifiable, Equatable {
    enum Step: Int, CaseIterable {
        case what, place, action, trigger

        var title: String {
            switch self {
            case .what: "What"
            case .place: "Where"
            case .action: "Action"
            case .trigger: "Trigger"
            }
        }
    }

    var step: Step
    var kind: ItemKind = .topHat
    /// The item once it is placed (or the one being edited).
    var itemID: UUID?
    /// Editing an item already in the scene, rather than adding one.
    var isEditing = false

    var id: String { isEditing ? "edit-\(itemID?.uuidString ?? "")" : "add" }

    static var add: ItemFlow { ItemFlow(step: .what) }

    static func edit(_ item: StageItem) -> ItemFlow {
        ItemFlow(step: item.kind.needsPlacing ? .action : .trigger, kind: item.kind, itemID: item.id, isEditing: true)
    }

    /// The steps this item goes through, for the indicator and for Back.
    var steps: [Step] {
        if isEditing { return kind.needsPlacing ? [.action, .trigger] : [.trigger] }
        return kind.needsPlacing ? Step.allCases : [.what, .trigger]
    }
}

struct ItemFlowSheet: View {
    @Binding var flow: ItemFlow?
    @Environment(StageStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        if let current = flow {
            NavigationStack {
                ItemFlowStep(flow: current, update: { flow = $0 }, close: close)
            }
            // Steps slide forward and back, so the flow reads as one sequence; a cross-fade with Reduce Motion.
            .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: current.step)
            .presentationDetents([Layout.placeDetent, .medium, .large], selection: $detent)
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            .presentationBackground(Tokens.Palette.sheet)
            .interactiveDismissDisabled(current.step == .place)
            // Dark like the camera chrome behind it, as in a pro camera app.
            .environment(\.colorScheme, .dark)
            .onChange(of: current.step, initial: true) { _, step in
                // Where stays short so the room shows; the choices get the whole sheet, so no row is cut off.
                detent = step == .place ? Layout.placeDetent : .large
            }
        }
    }

    private func close() { flow = nil }
}

private struct ItemFlowStep: View {
    let flow: ItemFlow
    let update: (ItemFlow?) -> Void
    let close: () -> Void
    @Environment(StageStore.self) private var store

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
            .id(flow.step)
            .transition(reduceMotion ? .opacity
                        : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                      removal: .move(edge: .leading).combined(with: .opacity)))
            .safeAreaInset(edge: .top, spacing: 0) { StepIndicator(flow: flow) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if canGoBack {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back", systemImage: "chevron.backward") { back() }
                            .tint(Tokens.Palette.ink)
                    }
                }
                // Close is always in the same place. Before anything is placed it cancels; after that it keeps
                // the item as it is, like a swipe down.
                ToolbarItem(placement: .topBarTrailing) {
                    Button(flow.itemID == nil ? "Cancel" : "Close", systemImage: "xmark") { close() }
                        .tint(Tokens.Palette.ink)
                }
            }
    }

    private var title: String {
        if flow.isEditing, let item = store.item(flow.itemID) { return item.name }
        switch flow.step {
        case .what: return "Add to your scene"
        case .place: return "Aim at a floor or table"
        case .action: return "Choose an action"
        case .trigger: return "Choose a trigger"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch flow.step {
        case .what: WhatStep(flow: flow, update: update)
        case .place: WhereStep(flow: flow, update: update)
        case .action: ActionStep(flow: flow, update: update, close: close)
        case .trigger: TriggerStep(flow: flow, close: close)
        }
    }

    private var canGoBack: Bool {
        guard let index = flow.steps.firstIndex(of: flow.step) else { return false }
        return index > 0
    }

    /// One step back. Leaving Action for Where takes the just-placed object away, so it can be placed again.
    private func back() {
        guard let index = flow.steps.firstIndex(of: flow.step), index > 0 else { return }
        var next = flow
        next.step = flow.steps[index - 1]
        if !flow.isEditing, let id = flow.itemID, next.step == .place || next.step == .what {
            store.remove(id)
            next.itemID = nil
        }
        update(next)
    }
}

/// "Step 2 of 4 · Where" over four short bars, the current one in the accent.
private struct StepIndicator: View {
    let flow: ItemFlow
    @Environment(\.kitAccent) private var accent

    var body: some View {
        let steps = flow.steps
        let index = steps.firstIndex(of: flow.step) ?? 0
        if steps.count > 1 {
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                HStack(spacing: Tokens.Space.xxs) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { offset, _ in
                        Capsule()
                            .fill(offset <= index ? accent.fill : Tokens.Palette.line)
                            .frame(height: Layout.stepBar)
                    }
                }
                Text("Step \(index + 1) of \(steps.count) · \(flow.step.title)")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
            .padding(.horizontal, Tokens.Space.lg)
            .padding(.vertical, Tokens.Space.xs)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(index + 1) of \(steps.count), \(flow.step.title)")
        }
    }
}

// MARK: Step 1, What

private struct WhatStep: View {
    private enum Category {
        case objects, backgrounds, accessories

        var choices: [ItemKind] {
            switch self {
            case .objects: ItemKind.objects
            case .backgrounds: ItemKind.backdrops
            case .accessories: ItemKind.accessories
            }
        }
    }

    let flow: ItemFlow
    let update: (ItemFlow?) -> Void
    @Environment(StageStore.self) private var store
    @State private var kind: ItemKind = .topHat

    private var category: Category {
        if kind.isBackdrop { return .backgrounds }
        if kind.isAccessory { return .accessories }
        return .objects
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.md) {
                Picker("Kind", selection: Binding(
                    get: { category },
                    set: { selection in
                        if selection != category, let first = selection.choices.first { kind = first }
                    }
                )) {
                    Text("Objects").tag(Category.objects)
                    Text("Backgrounds").tag(Category.backgrounds)
                    Text("Accessories").tag(Category.accessories)
                }
                .pickerStyle(.segmented)

                if !kind.isAccessory {
                    Text(kind.isBackdrop
                         ? "A background fills the frame behind you, like a video-call background."
                         : "An object sits on a floor or table in your room.")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Tokens.Space.sm, alignment: .top),
                                         count: Layout.kindColumns),
                          spacing: Tokens.Space.sm) {
                    ForEach(category.choices) { choice in
                        KindTile(kind: choice, isSelected: choice == kind) { kind = choice }
                    }
                }
                .sensoryFeedback(Tokens.Haptic.select, trigger: kind)

                if kind.isAccessory {
                    Text("Worn accessories find you when switched on. Nothing to place.")
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Tokens.Space.lg)
            .padding(.vertical, Tokens.Space.md)
        }
        .background(Tokens.Palette.ground)
        .safeAreaInset(edge: .bottom) {
            Button(kind.needsPlacing ? "Next: place it" : "Add \(kind.title.lowercased())") { next() }
                .primaryAction()
                .padding(.horizontal, Tokens.Space.lg)
                .padding(.vertical, Tokens.Space.sm)
                .background(Tokens.Palette.sheet)
                .overlay(alignment: .top) { Divider() }
        }
        .onAppear { kind = flow.kind }
    }

    private func next() {
        var next = flow
        next.kind = kind
        if !kind.needsPlacing {
            guard let item = store.add(kind) else { return }
            next.itemID = item.id
            next.step = .trigger
        } else {
            next.step = .place
        }
        update(next)
    }
}

/// A choice: a large tile with the prop's picture and its name under it. Selected: accent wash and ring.
struct KindTile: View {
    let kind: ItemKind
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.kitAccent) private var accent

    var body: some View {
        Button(action: action) {
            VStack(spacing: Tokens.Space.xs) {
                PropPicture(kind: kind, isSelected: isSelected)
                    .padding(Tokens.Space.xs)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.propTile)
                    .background(isSelected ? accent.soft : Tokens.Palette.sheet,
                                in: RoundedRectangle(cornerRadius: Tokens.Radius.glass / 2))
                    .overlay {
                        RoundedRectangle(cornerRadius: Tokens.Radius.glass / 2)
                            .strokeBorder(isSelected ? accent.fill : Tokens.Palette.line,
                                          lineWidth: isSelected ? Tokens.Stroke.selected : Tokens.Stroke.border)
                    }
                Text(kind.title)
                    .font(Tokens.Typo.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(Tokens.Palette.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: Step 2, Where

private struct WhereStep: View {
    let flow: ItemFlow
    let update: (ItemFlow?) -> Void
    @Environment(StageStore.self) private var store
    @State private var placed = 0
    @State private var switchError: String?

    var body: some View {
        if store.camera == .front { frontCamera } else { placing }
    }

    /// Objects are placed with the back camera, which maps the room.
    private var frontCamera: some View {
        Form {
            Label("Camera: Front. Objects are placed with the back camera.", systemImage: "iphone.rear.camera")
                .font(Tokens.Typo.body)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let switchError {
                Label(switchError, systemImage: "exclamationmark.triangle")
                    .font(Tokens.Typo.subhead)
                    .foregroundStyle(Tokens.Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentMargins(.top, Tokens.Space.xs, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            Button {
                switchError = nil
                Task { switchError = await store.switchCamera(to: .back)?.message }
            } label: {
                HStack(spacing: Tokens.Space.sm) {
                    if store.isSwitchingCamera { ProgressView() }
                    Text(store.isSwitchingCamera ? "Switching. Keep the phone still." : "Switch to the back camera")
                }
                .frame(maxWidth: .infinity)
            }
            .primaryAction()
            .disabled(store.isSwitchingCamera)
            .padding(.horizontal, Tokens.Space.lg)
            .padding(.vertical, Tokens.Space.sm)
            .background(Tokens.Palette.sheet)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private var placing: some View {
        Form {
            Label(store.canPlace ? "The dot is on a surface." : "Move until the dot sits on a floor or table.",
                  systemImage: store.canPlace ? "checkmark.circle" : "viewfinder")
                .font(Tokens.Typo.body)
                .foregroundStyle(Tokens.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
        }
        .contentMargins(.top, Tokens.Space.xs, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            Button {
                place()
            } label: {
                Label("Place \(flow.kind.title.lowercased())", systemImage: "plus.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .primaryAction()
            .disabled(!store.canPlace)
            .sensoryFeedback(Tokens.Haptic.success, trigger: placed)
            .accessibilityHint(store.canPlace ? "Puts it where the dot is" : "Point the camera at a floor or table first")
            .padding(.horizontal, Tokens.Space.lg)
            .padding(.vertical, Tokens.Space.sm)
            .background(Tokens.Palette.sheet)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private func place() {
        guard let item = store.add(flow.kind) else { return }
        placed += 1
        var next = flow
        next.itemID = item.id
        next.step = .action
        update(next)
    }
}

// MARK: Step 3, Action

private struct ActionStep: View {
    let flow: ItemFlow
    let update: (ItemFlow?) -> Void
    let close: () -> Void
    @Environment(StageStore.self) private var store

    var body: some View {
        if let item = store.item(flow.itemID) {
            Form {
                Section {
                    ForEach(Effect.allCases.filter(\.isAvailable)) { effect in
                        ChoiceRow(title: effect.title, detail: effect.detail, symbol: effect.flowSymbol,
                                  isSelected: item.effect == effect) {
                            edit(item) { $0.effect = effect }
                        }
                    }
                }
                if flow.isEditing { EditActions(itemID: item.id, close: close) }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Next: choose its trigger") {
                    var next = flow
                    next.step = .trigger
                    update(next)
                }
                .primaryAction()
                .padding(.horizontal, Tokens.Space.lg)
                .padding(.vertical, Tokens.Space.sm)
                .background(Tokens.Palette.sheet)
                .overlay(alignment: .top) { Divider() }
            }
        } else {
            ItemGone()
        }
    }

    private func edit(_ item: StageItem, _ change: (inout StageItem) -> Void) {
        var item = item
        change(&item)
        store.update(item)
    }
}

// MARK: Step 4, Trigger

private struct TriggerStep: View {
    let flow: ItemFlow
    let close: () -> Void
    @Environment(StageStore.self) private var store
    @Environment(WatchLink.self) private var watch
    @Environment(HeadLink.self) private var head

    var body: some View {
        if let item = store.item(flow.itemID) {
            let watchLive = [.live, .demo].contains(watch.status(at: .now))
            let headLive = head.status(at: .now) == .live
            let leaders = store.possibleLeaders(for: item.id)
            Form {
                if item.kind.isAccessory {
                    Section {
                        Text("It appears on your head when switched on. Link it to a background to fire both together.")
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Section {
                    ForEach([WristGesture.raise, .turn, .tap]) { gesture in
                        gestureRow(gesture, item)
                    }
                } header: {
                    sectionHeader(watchLive ? "Apple Watch" : "Apple Watch · not connected")
                }
                Section {
                    ForEach([WristGesture.nod, .shake]) { gesture in
                        gestureRow(gesture, item)
                    }
                } header: {
                    sectionHeader(headLive ? "AirPods" : "AirPods · not connected")
                } footer: {
                    if !watchLive || !headLive {
                        Text("You can still choose these, and rehearse with Test on the scene.")
                    }
                }
                Section {
                    gestureRow(.wristMove, item)
                    gestureRow(.headMove, item)
                    // MOVES: record a custom wrist or head move, used by "My wrist move" and "My head move".
                    RecordMoveRow()
                } header: {
                    sectionHeader("My move")
                } footer: {
                    Text("Record a move of your own once, then use it as a trigger.")
                }
                Section {
                    ChoiceRow(title: "Another item", detail: leaders.isEmpty ? "Place another item first." : "Does whatever that item does.",
                              symbol: "link", isSelected: { if case .follows = item.start { true } else { false } }(),
                              isEnabled: !leaders.isEmpty) {
                        if let first = leaders.first, case .gesture = item.start {
                            edit(item) { $0.start = .follows(first.id, delay: Layout.cueDelayStep) }
                        }
                    }
                    if case let .follows(leader, delay) = item.start {
                        Picker("Follows", selection: Binding(
                            get: { leader },
                            set: { newLeader in edit(item) { $0.start = .follows(newLeader, delay: delay) } }
                        )) {
                            ForEach(leaders) { candidate in Text(candidate.name).tag(candidate.id) }
                        }
                        Stepper(value: Binding(
                            get: { delay },
                            set: { newDelay in edit(item) { $0.start = .follows(leader, delay: newDelay) } }
                        ), in: 0...Layout.maxCueDelay, step: Layout.cueDelayStep) {
                            LabeledContent("Delay") {
                                Text(CueWords.seconds(delay)).font(Tokens.Typo.data)
                            }
                        }
                        .accessibilityValue(CueWords.seconds(delay))
                    }
                } header: {
                    sectionHeader("Linked")
                }
                Section {
                    Toggle("Starts visible", isOn: Binding(
                        get: { store.item(item.id)?.startsVisible ?? false },
                        set: { value in edit(item) { $0.startsVisible = value } }
                    ))
                } footer: {
                    Text(item.startsVisible
                         ? "Shown when the performance starts, so its trigger makes it vanish."
                         : "Hidden when the performance starts, so its trigger makes it appear.")
                }
                if flow.isEditing { EditActions(itemID: item.id, close: close) }
            }
            .safeAreaInset(edge: .bottom) {
                Button(flow.isEditing ? "Done" : "Add to scene") { close() }
                    .primaryAction()
                    .padding(.horizontal, Tokens.Space.lg)
                    .padding(.vertical, Tokens.Space.sm)
                    .background(Tokens.Palette.sheet)
                    .overlay(alignment: .top) { Divider() }
            }
        } else {
            ItemGone()
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(Tokens.Typo.caption)
            .foregroundStyle(Tokens.Palette.ink2)
            .textCase(nil)
    }

    private func gestureRow(_ gesture: WristGesture, _ item: StageItem) -> some View {
        ChoiceRow(title: gesture.title, detail: nil, symbol: gesture.symbol,
                  isSelected: item.start == .gesture(gesture)) {
            edit(item) { $0.start = .gesture(gesture) }
        }
    }

    private func edit(_ item: StageItem, _ change: (inout StageItem) -> Void) {
        guard var item = store.item(item.id) else { return }
        change(&item)
        store.update(item)
    }
}

// MARK: Shared rows

/// A list row that is one choice: symbol, title, optional detail line, and a checkmark when chosen.
private struct ChoiceRow: View {
    let title: String
    let detail: String?
    let symbol: String
    let isSelected: Bool
    var isEnabled = true
    let action: () -> Void
    @Environment(\.kitAccent) private var accent

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Space.sm) {
                Image(systemName: symbol)
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(isSelected ? AnyShapeStyle(accent.fill)
                                     : AnyShapeStyle(isEnabled ? Tokens.Palette.ink : Tokens.Palette.ink3))
                    .frame(width: Tokens.Space.touch)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                    Text(title)
                        .font(Tokens.Typo.body)
                        .foregroundStyle(isEnabled ? Tokens.Palette.ink : Tokens.Palette.ink3)
                    if let detail {
                        Text(detail)
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: Tokens.Space.xs)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(Tokens.Typo.headline)
                        .foregroundStyle(accent.fill)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Tokens.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .listRowInsets(EdgeInsets(top: Tokens.Space.xxs, leading: Tokens.Space.xs,
                                  bottom: Tokens.Space.xxs, trailing: Tokens.Space.md))
        .sensoryFeedback(Tokens.Haptic.select, trigger: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(detail.map { "\(title). \($0)" } ?? title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Try it and Delete, when editing an item already in the scene.
private struct EditActions: View {
    let itemID: UUID
    let close: () -> Void
    @Environment(StageStore.self) private var store
    @State private var tries = 0

    var body: some View {
        Section {
            Button {
                tries += 1
                store.toggle(itemID)
            } label: {
                Label(store.isVisible(itemID) ? "Try it: hide" : "Try it: show", systemImage: "play")
            }
            .sensoryFeedback(Tokens.Haptic.select, trigger: tries)
            .accessibilityHint("Switches this item now, as its trigger would")

            Button(role: .destructive) {
                store.remove(itemID)
                close()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

private struct ItemGone: View {
    var body: some View {
        ContentUnavailableView("Item removed", systemImage: "trash", description: Text("Tap another item in your scene."))
    }
}

private extension Effect {
    var flowSymbol: String {
        switch self {
        case .appear: "sparkle"
        case .flyIn: "arrow.down.right"
        case .float: "arrow.up.to.line"
        case .followMe: "person.and.arrow.left.and.arrow.right"
        }
    }
}
