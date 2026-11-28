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
