//  CameraAccessNotice.swift
//  When camera access is denied or restricted, the stage is black with no way forward. This covers it with
//  a plain reason and one button to Settings, and checks again whenever the app becomes active.
//  Never shown in the Simulator, which has no camera (the stage there is a labelled stand-in).

import AVFoundation
import SwiftUI
import UIKit

struct CameraAccessNotice: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var blocked = CameraAccessNotice.isBlocked

    var body: some View {
        Group {
            if blocked {
                notice
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { blocked = Self.isBlocked }
        }
    }

    private var notice: some View {
        VStack(spacing: Tokens.Space.md) {
            Spacer()
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Label("Magic Trick Cam needs the camera to show your room", systemImage: "camera")
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(Tokens.Palette.ink)
                Text("Turn on Camera for Magic Trick Cam in Settings, then come back.")
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Open Settings", systemImage: "gear") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .primaryAction()
            .accessibilityHint("Opens Magic Trick Cam in Settings")
            Spacer()
        }
        .frame(maxWidth: Layout.trayMaxWidth)
        .padding(.horizontal, Tokens.Space.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A solid paper layer, not glass: the stage behind is black and nothing on it works without the camera.
        .background(Tokens.Palette.paper.ignoresSafeArea())
    }

    static var isBlocked: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted: true
        default: false
        }
        #endif
    }
}
