//  StageLabView.swift
//  DEBUG ONLY: a harness to exercise the stage on its own (add each kind, toggle items, switch mode).
//  Open with `-screen stagelab`; `-stagePreset setup|perform|all` fills it for screenshots.

#if DEBUG
import SwiftUI

extension LaunchScreen { static let stageLab: LaunchScreen = "stagelab" }

struct StageLabView: View {
    @State private var store = StageStore()
    @State private var didPreset = false

    var body: some View {
        StageView(store: store)
            .overlay(alignment: .bottom) { controls }
            .renderSignal(.stageLab)
            .task { await preset() }
    }

    private var controls: some View {
        VStack(spacing: Tokens.Space.xs) {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(store.items) { item in
                        Button(item.name) { store.toggle(item.id) }
                            .buttonStyle(.bordered)
                            .tint(store.isVisible(item.id) ? .green : .gray)
                    }
                }
            }
            HStack {
                Menu("Add") {
                    ForEach(ItemKind.allCases) { kind in
                        Button(kind.title) { store.add(kind) }
                    }
                }
                .buttonStyle(.borderedProminent)
                Button(store.mode == .setup ? "Perform" : "Setup") {
                    store.setMode(store.mode == .setup ? .perform : .setup)
                }
                .buttonStyle(.bordered)
                Text(store.canPlace ? "Surface" : "No surface").font(Tokens.Typo.caption).foregroundStyle(.white)
            }
        }
        .padding()
    }

    private func preset() async {
        guard !didPreset else { return }
        didPreset = true
        let name = UserDefaults.standard.string(forKey: "stagePreset") ?? ""
        guard !name.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(300))
        let kinds: [ItemKind] = name == "all"
            ? ItemKind.allCases
            : [.curtain, .topHat, .crystalBall, .playingCard, .giftBox, .balloon, .tadaSign]
        var added: [StageItem] = []
        for kind in kinds { if let item = store.add(kind) { added.append(item) } }
        // Show every other object; the rest stay hidden (ghosts in setup, gone in perform).
        for (index, item) in added.enumerated() where index % 2 == 0 {
            var shown = item
            shown.startsVisible = true
            store.update(shown)
            store.toggle(item.id)
        }
        if name == "perform" {
            store.setMode(.perform)
        } else {
            store.selection = added.first { $0.kind == .crystalBall }?.id
        }
    }
}
#endif
