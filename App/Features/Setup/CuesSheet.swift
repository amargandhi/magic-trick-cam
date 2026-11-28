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
    }
}

/// Rules in plain words: "On Raise wrist", "0.5 s after Top hat".
enum CueWords {
    static func rule(for item: StageItem, in store: StageStore) -> String {
        switch item.start {
        case .gesture(let gesture):
            return "On \(gesture.title)"
        case .follows(let leader, let delay):
            let name = store.item(leader)?.name ?? "another item"
            return delay > 0 ? "\(seconds(delay)) after \(name)" : "With \(name)"
        }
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

    /// What the picker shows: one of the three gestures, or "Another item".
    private enum Trigger: Hashable {
        case gesture(WristGesture)
        case another
    }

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
                Picker("Trigger", selection: triggerBinding(item, leaders: leaders)) {
                    ForEach(WristGesture.triggers) { gesture in
                        Label(gesture.title, systemImage: gesture.symbol).tag(Trigger.gesture(gesture))
                    }
                    Label("Another item", systemImage: "link")
                        .tag(Trigger.another)
                        .selectionDisabled(leaders.isEmpty)
                }
                .pickerStyle(.inline)
                .labelsHidden()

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
                ForEach(Effect.allCases) { effect in
                    Button {
                        update { $0.effect = effect }
                    } label: {
                        HStack {
                            Text(effect.title)
                                .foregroundStyle(effect.isAvailable ? Tokens.Palette.ink : Tokens.Palette.ink3)
                            Spacer()
                            if !effect.isAvailable {
                                Text("Later").font(Tokens.Typo.caption).foregroundStyle(Tokens.Palette.ink3)
                            } else if item.effect == effect {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .frame(minHeight: Tokens.Space.touch)
                    }
                    .disabled(!effect.isAvailable)
                    .accessibilityLabel(effect.isAvailable ? effect.title : "\(effect.title), later")
                    .accessibilityAddTraits(item.effect == effect ? .isSelected : [])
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

    private func triggerBinding(_ item: StageItem, leaders: [StageItem]) -> Binding<Trigger> {
        Binding(
            get: {
                switch item.start {
                case .gesture(let gesture): .gesture(gesture)
                case .follows: .another
                }
            },
            set: { choice in
                switch choice {
                case .gesture(let gesture): update { $0.start = .gesture(gesture) }
                case .another:
                    if let first = leaders.first { update { $0.start = .follows(first.id, delay: 0.5) } }
                }
            }
        )
    }
}
