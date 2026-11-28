//  Layout.swift
//  App-specific layout constants. Tokens.swift is copied from the kit unchanged; add app values here.

import SwiftUI

nonisolated enum Layout {
    /// Sidebar column of the root split view.
    static let sidebarMin: CGFloat = 280
    static let sidebarIdeal: CGFloat = 340
    static let sidebarMax: CGFloat = 420
    /// Content column for single-column screens (onboarding, the paywall's success state).
    static let paywallColumn: CGFloat = 560
    /// Large status glyph on success screens.
    static let heroGlyph: CGFloat = 56
    /// ProgressDial ring.
    static let dialSize: CGFloat = 120
    static let dialStroke: CGFloat = 8
    /// Live sparklines on the Apple Watch screen.
    static let sparklineHeight: CGFloat = 64
    /// A choice in the stage tray (symbol over title).
    static let trayChoiceWidth: CGFloat = 84
    /// Widest the setup controls get on a wide window, so they stay a phone-sized tray.
    static let trayMaxWidth: CGFloat = 520
    /// The dot in the "Not recording" indicator (nothing is drawn while a recording is captured).
    static let recordDot: CGFloat = 10
    /// The 3-2-1 countdown disc.
    static let countdownDisc: CGFloat = 120
    /// Seconds between recording starting and the trick starting, to step into frame.
    static let countdownSeconds = 3
    /// How long the "heard a gesture" readout stays up, in seconds.
    /// Width of the controls column in landscape on a phone (the stage keeps the rest).
    static let sidePanelWidth: CGFloat = 340
    static let gestureFlash: Double = 1.6
    /// The camera-style record button: outer ring, inner red disc, ring width.
    static let recordButton: CGFloat = 72
    static let recordInner: CGFloat = 58
    static let recordRing: CGFloat = 4
    /// A prop in the setup strip (symbol tile with its name under it).
    /// How far "Camera: Back" may shrink in the top bar before it would clip.
    static let cameraNameMinScale: CGFloat = 0.7
    static let propTile: CGFloat = 96
    /// The side of a rendered prop thumbnail, in points (Quick Look renders it at the display scale).
    static let propThumbnail: CGFloat = 96
    /// The picture of a placed item in the scene's list.
    static let propChip: CGFloat = 32
    /// The state dot beside a remote's icon in the status strip.
    static let statusDot: CGFloat = 6
    /// The add flow's sheet height on the Where step: short, so the reticle and the room stay in view.
    static let placeDetent = PresentationDetent.height(300)
    /// How dark the scrim under camera panels is (0 to 1), so text reads over any camera image.
    static let chromeScrim: Double = 0.55
    /// Seconds the phone must stay turned (objects on the screen side) before switching to the front camera.
    static let holdStill: Double = 1
    /// Height of the scene's red Perform button.
    static let performHeight: CGFloat = 56
    /// Columns in the add flow's What grid: nine objects make a full 3 by 3.
    static let kindColumns = 3
    /// One bar of the add flow's step indicator.
    static let stepBar: CGFloat = 4
    /// Seconds of scanning before "Continue anyway" appears, so nobody is stuck on Make scene.
    static let scanPatience: Double = 10
    /// Where the chosen performing camera (back or front) is remembered.
    static let performCameraKey = "performCamera"
    /// Cue delays: 0 to 3 seconds in half-second steps.
    static let maxCueDelay: Double = 3
    static let cueDelayStep: Double = 0.5
}

extension View {
    /// Apply once at the root (and in previews): paper background and the kit accent.
    /// Use this instead of the kit's `kitRoot()`, whose root-wide ink foreground turns the labels of
    /// `.glassProminent` buttons dark on the accent fill.
    func appRoot() -> some View {
        background(Tokens.Palette.paper.ignoresSafeArea())
            .kitAccent(Tokens.accent)
    }
}

extension View {
    /// The one primary action on a screen, for a `Button` with its own label: the kit's
    /// `KitButtonStyle(kind: .primary)` (App/Kit/PrimaryButton.swift), so it looks exactly like
    /// `PrimaryButton`. Glass prominent in the accent with an `accent.on` label; a rounded rectangle at
    /// accessibility sizes; a flat, readable capsule when disabled.
    func primaryAction() -> some View {
        buttonStyle(KitButtonStyle(kind: .primary))
    }
}
