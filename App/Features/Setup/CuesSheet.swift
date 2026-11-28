//  CuesSheet.swift
//  Every placed item with its rule in words, and the cue editor for one item.

import SwiftUI

struct CuesSheet: View {
    @Environment(StageStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    ContentUnavailableView(
                        "Nothing placed yet",
                        systemImage: "hat.cap",
                        description: Text("Aim at a surface, pick something from the tray and press Place.")
                    )
                } else {
                    List(store.items) { item in
                        NavigationLink(value: item.id) {
                            HStack(spacing: Tokens.Space.sm) {
                                Image(systemName: item.kind.symbol)
                                    .font(Tokens.Typo.headline)
                                    .frame(width: Tokens.Space.touch)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                                    Text(item.name).font(Tokens.Typo.body)
                                    Text(CueWords.rule(for: item, in: store))
                                        .font(Tokens.Typo.caption)
                                        .foregroundStyle(Tokens.Palette.ink2)
                                }
                            }
                            .frame(minHeight: Tokens.Space.touch)
                        }
                        .accessibilityLabel("\(item.name), \(CueWords.rule(for: item, in: store))")
                    }
                }
            }
            .navigationTitle("Cues")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { id in CueEditor(itemID: id) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Tokens.Palette.sheet)
    }
}

/// Rules in plain words: "On Raise wrist", "0.5 s after Top hat".
enum CueWords {
    static func rule(for item: StageItem, in store: StageStore) -> String {
        let trigger: String
        switch item.start {
        case .gesture(let gesture):
            trigger = "On \(gesture.title)"
        case .follows(let leader, let delay):
            let name = store.item(leader)?.name ?? "another item"
            trigger = delay > 0 ? "\(seconds(delay)) after \(name)" : "With \(name)"
        }
        // Backgrounds always fade, so their effect is never named.
        guard !item.kind.isBackdrop, item.effect != .appear else { return trigger }
        return "\(trigger) · \(item.effect.title)"
    }

    static func seconds(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1))) + " s"
    }
}

// MARK: Editor

struct CueEditor: View {
    let itemID: UUID
    @Environment(StageStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var tries = 0

    var body: some View {
        if let item = store.item(itemID) {
            form(item)
                .navigationTitle(item.name)
                .navigationBarTitleDisplayMode(.inline)
                .onAppear { store.selection = itemID }
        } else {
            ContentUnavailableView("Item removed", systemImage: "trash", description: Text("Pick another item from Cues."))
        }
    }

    private func form(_ item: StageItem) -> some View {
        let leaders = store.possibleLeaders(for: itemID)
        return Form {
            Section("Name") {
                TextField("Name", text: binding(\.name, item))
                    .font(Tokens.Typo.body)
                    .accessibilityLabel("Name")
            }

            Section("Switches on and off with") {
                triggerGroup("Watch", symbol: "applewatch", gestures: WristGesture.triggers.filter { !$0.needsAirPods }, item: item)
                triggerGroup("AirPods", symbol: "airpods", gestures: WristGesture.triggers.filter(\.needsAirPods), item: item)

                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    groupTitle("Linked", symbol: "link")
                    CueChip(title: leaders.isEmpty ? "Another item (place one first)" : "Another item",
                            symbol: "link",
                            isSelected: { if case .follows = item.start { true } else { false } }(),
                            isEnabled: !leaders.isEmpty) {
                        if let first = leaders.first, case .gesture = item.start {
                            update { $0.start = .follows(first.id, delay: 0.5) }
                        }
                    }
                }

                // MOVES: record a custom wrist or head move, used by "My wrist move" and "My head move".
                RecordMoveRow()

                if case let .follows(leader, delay) = item.start {
                    Picker("Follows", selection: Binding(
                        get: { leader },
                        set: { newLeader in update { $0.start = .follows(newLeader, delay: delay) } }
                    )) {
                        ForEach(leaders) { candidate in
                            Text(candidate.name).tag(candidate.id)
                        }
                    }
                    Stepper(value: Binding(
                        get: { delay },
                        set: { newDelay in update { $0.start = .follows(leader, delay: newDelay) } }
                    ), in: 0...Layout.maxCueDelay, step: Layout.cueDelayStep) {
                        HStack {
                            Text("Delay")
                            Spacer()
                            Text(CueWords.seconds(delay))
                                .font(Tokens.Typo.data)
                                .foregroundStyle(Tokens.Palette.ink2)
                        }
                    }
                    .accessibilityLabel("Delay")
                    .accessibilityValue(CueWords.seconds(delay))
                }

                // MOVES: the record-my-move row goes here
            }

            Section {
                Toggle("Starts visible", isOn: binding(\.startsVisible, item))
            } footer: {
                Text(item.startsVisible
                     ? "Shown when the performance starts, so its first cue makes it vanish."
                     : "Hidden when the performance starts, so its first cue makes it appear.")
                    .font(Tokens.Typo.caption)
            }

            Section("Effect") {
                if item.kind.isBackdrop {
                    Text("A background fades in and out.")
                        .font(Tokens.Typo.body)
                        .foregroundStyle(Tokens.Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: Tokens.Space.sm) {
                        ChipFlow(spacing: Tokens.Space.xs) {
                            ForEach(Effect.allCases) { effect in
                                CueChip(title: effect.isAvailable ? effect.title : "\(effect.title) (later)",
                                        symbol: effect.chipSymbol,
                                        isSelected: item.effect == effect,
                                        isEnabled: effect.isAvailable) {
                                    update { $0.effect = effect }
                                }
                                .accessibilityHint(effect.detail)
                            }
                        }
                        Text(item.effect.detail)
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, Tokens.Space.xxs)
                }
            }

            Section {
                Button {
                    tries += 1
                    store.toggle(itemID)
                } label: {
                    Label(store.isVisible(itemID) ? "Try it: hide" : "Try it: show", systemImage: "play")
                        .frame(minHeight: Tokens.Space.touch)
                }
                .sensoryFeedback(Tokens.Haptic.select, trigger: tries)
                .accessibilityHint("Switches this item now, as its cue would")

                Button(role: .destructive) {
                    store.remove(itemID)
                    dismiss()
                } label: {
                    Label("Delete", systemImage: "trash")
                        .frame(minHeight: Tokens.Space.touch)
                }
            }
        }
    }

    private func groupTitle(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(Tokens.Typo.caption)
            .foregroundStyle(Tokens.Palette.ink2)
            .accessibilityAddTraits(.isHeader)
    }

    /// One remote's gestures as chips, under the remote's name.
    private func triggerGroup(_ title: String, symbol: String, gestures: [WristGesture], item: StageItem) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            groupTitle(title, symbol: symbol)
            ChipFlow(spacing: Tokens.Space.xs) {
                ForEach(gestures) { gesture in
                    CueChip(title: gesture.chipTitle, symbol: gesture.symbol,
                            isSelected: item.start == .gesture(gesture)) {
                        update { $0.start = .gesture(gesture) }
                    }
                    .accessibilityLabel(gesture.title)
                }
            }
        }
        .padding(.vertical, Tokens.Space.xxs)
    }

    private func binding<Value>(_ path: WritableKeyPath<StageItem, Value>, _ fallback: StageItem) -> Binding<Value> {
        Binding(
            get: { (store.item(itemID) ?? fallback)[keyPath: path] },
            set: { value in update { $0[keyPath: path] = value } }
        )
    }

    private func update(_ change: (inout StageItem) -> Void) {
        guard var item = store.item(itemID) else { return }
        change(&item)
        store.update(item)
    }
}

// MARK: Chips

/// A compact choice: symbol and title in a capsule. Selected: accent fill with the accent's label colour.
struct CueChip: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    var isEnabled = true
    let action: () -> Void
    @Environment(\.kitAccent) private var accent

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(Tokens.Typo.subhead)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? accent.on : (isEnabled ? Tokens.Palette.ink : Tokens.Palette.ink3))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Tokens.Space.sm)
                .frame(minHeight: Tokens.Space.touch)
                .background(isSelected ? accent.fill : Color.clear, in: Capsule())
                .overlay { Capsule().strokeBorder(isSelected ? Color.clear : Tokens.Palette.line, lineWidth: Tokens.Stroke.border) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Lays chips out in rows, wrapping to the next row when one is full (so large text never truncates).
struct ChipFlow: SwiftUI.Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

private extension Effect {
    var chipSymbol: String {
        switch self {
        case .appear: "sparkle"
        case .flyIn: "arrow.down.right"
        case .float: "arrow.up.to.line"
        case .followMe: "person.and.arrow.left.and.arrow.right"
        }
    }
}

private extension WristGesture {
    /// One word for a chip; the group heading says which remote, and VoiceOver reads the full title.
    var chipTitle: String {
        switch self {
        case .raise: "Raise"
        case .turn: "Turn"
        case .tap: "Tap"
        case .nod: "Nod"
        case .shake: "Shake"
        case .flick: "Flick"
        }
    }
}
