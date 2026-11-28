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
            .overlay(alignment: .center) {
                #if targetEnvironment(simulator)
                Text("Simulator stand-in, no camera")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(.white)
                    .padding(.horizontal, Tokens.Space.sm)
                    .padding(.vertical, Tokens.Space.xs)
                    .background(.black.opacity(0.55), in: Capsule())
                    .allowsHitTesting(false)
                #endif
            }
            #if DEBUG && !targetEnvironment(simulator)
            // Temporary: tries the back-to-front camera hand-over on a real phone before the redesigned
            // Perform screen brings its own camera control. Remove when that lands.
            .overlay(alignment: .leading) { CameraFlipTest(store: store) }
            #endif
            .onAppear { StageRenderer.shared.attach(to: store) }
    }
}

#if DEBUG && !targetEnvironment(simulator)
private struct CameraFlipTest: View {
    let store: StageStore
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Button {
                Task {
                    note = "Switching. Keep the phone still."
                    let target: StageCamera = store.camera == .back ? .front : .back
                    let error = await store.switchCamera(to: target)
                    note = error?.message ?? (store.camera == .front ? "Front camera" : "Back camera")
                }
            } label: {
                Label("Flip (test)", systemImage: "arrow.triangle.2.circlepath.camera")
                    .font(Tokens.Typo.caption)
                    .frame(minHeight: Tokens.Space.touch)
            }
            .buttonStyle(.glass)
            .tint(.primary)
            .disabled(store.isSwitchingCamera)
            if let note {
                Text(note)
                    .font(Tokens.Typo.caption)
                    .padding(.horizontal, Tokens.Space.sm)
                    .padding(.vertical, Tokens.Space.xs)
                    .glassEffect()
            }
        }
        .padding(.leading, Tokens.Space.md)
    }
}
#endif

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
