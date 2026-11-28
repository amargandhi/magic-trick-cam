//  StageView.swift
//  The camera view with the placed items. One instance stays alive under both setup and perform;
//  the ARView behind it lives for the whole app run (`StageRenderer.shared`).

import SwiftUI

struct StageView: View {
    let store: StageStore

    init(store: StageStore) {
        self.store = store
    }

    var body: some View {
        StageContainer(renderer: StageRenderer.shared)
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                #if targetEnvironment(simulator)
                Text("Simulator stand-in, no camera")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(.white)
                    .padding(.horizontal, Tokens.Space.sm)
                    .padding(.vertical, Tokens.Space.xs)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(.top, Tokens.Space.sm)
                    .allowsHitTesting(false)
                #endif
            }
            .onAppear { StageRenderer.shared.attach(to: store) }
    }
}

private struct StageContainer: UIViewRepresentable {
    let renderer: StageRenderer

    func makeUIView(context: Context) -> UIView {
        // The same view every time, so the AR session is never recreated.
        let host = UIView()
        host.backgroundColor = .black
        embed(in: host)
        return host
    }

    func updateUIView(_ host: UIView, context: Context) {
        if renderer.container.superview !== host { embed(in: host) }
    }

    private func embed(in host: UIView) {
        let view = renderer.container
        view.removeFromSuperview()
        view.frame = host.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(view)
    }
}
