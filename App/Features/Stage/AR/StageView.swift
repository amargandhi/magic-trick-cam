//  StageView.swift
//  PLACEHOLDER until the AR stage lands (branch `stage` replaces this file).
//  It accepts every placement and draws nothing, so the setup and perform screens can be built against it.

import SwiftUI

/// The camera view with the placed items. One instance stays alive under both setup and perform.
struct StageView: View {
    let store: StageStore
    @State private var renderer = PlaceholderRenderer()

    var body: some View {
        ZStack {
            Color.black
            Text("Stage placeholder")
                .font(Tokens.Typo.caption)
                .foregroundStyle(.white.opacity(0.6))
        }
        .ignoresSafeArea()
        .onAppear {
            store.attach(renderer)
            store.canPlace = true
        }
    }
}

private final class PlaceholderRenderer: StageRendering {
    func place(_ item: StageItem) -> Bool { true }
    func remove(_ id: UUID) {}
    func setVisible(_ visible: Bool, for item: StageItem, animated: Bool) {}
    func setMode(_ mode: StageMode) {}
    func setSelection(_ id: UUID?) {}
}
