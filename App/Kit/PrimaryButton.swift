//  PrimaryButton.swift
//  The one prominent action on a screen: the system `.glassProminent` Liquid Glass style in the accent,
//  with an `accent.on` label. Light haptic, loading state, and a disabled state that still reads.

import SwiftUI

public struct PrimaryButton: View {
    public enum Kind: Sendable {
        /// `.buttonStyle(.glassProminent)` tinted with the accent, `accent.on` label. One per screen.
        case primary
        /// Hairline border on sheet.
        case secondary
        /// Text only, in ink, for tertiary actions ("Maybe later", "Restore purchases").
        case quiet
    }

    private let title: String
    private let systemImage: String?
    private let kind: Kind
    private let isLoading: Bool
    private let action: () -> Void
    @State private var taps = 0
    @Environment(\.kitAccent) private var accent

    public init(_ title: String,
                systemImage: String? = nil,
                kind: Kind = .primary,
                isLoading: Bool = false,
                action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.kind = kind
        self.isLoading = isLoading
        self.action = action
    }

    public var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: Tokens.Space.xs) {
                if isLoading {
                    // Tinted like the label: the glass button's accent tint made it blue on blue in dark.
                    ProgressView()
                        .controlSize(.small)
                        .tint(kind == .primary ? accent.on : Tokens.Palette.ink2)
                } else if let systemImage {
                    Image(systemName: systemImage).accessibilityHidden(true)
                }
                Text(title)
            }
        }
        // No `.disabled(isLoading)`: that would grey the glass out mid-purchase. While loading,
        // KitButtonStyle keeps the full look and ignores taps (so no repeat purchase and no haptic).
        .buttonStyle(KitButtonStyle(kind: kind, isLoading: isLoading))
        .sensoryFeedback(Tokens.Haptic.press, trigger: taps)
        .accessibilityLabel(title)
        .accessibilityValue(isLoading ? "Loading" : "")
    }
}

/// The kit's button treatment on its own, for `Button`s that need a custom label.
///
/// - `.primary`: the system `.glassProminent` style (iOS 26, `GlassProminentButtonStyle`) tinted with
///   `accent.fill`, label in `accent.on`, `.controlSize(.large)`, full width.
/// - `.secondary` / `.quiet`: flat capsules, with an ink wash when pressed.
/// - Disabled (and not loading), every kind turns flat: `Palette.soft` fill, `ink3` label, hairline border
///   (`.quiet` keeps no fill or border). ink3 on soft is at least 4.68:1 in every theme and scheme
///   (Ink 4.68 / 6.08, Plum 4.86 / 6.14, Track 4.68 / 6.02, light / dark), so it clears 3:1 and 4.5:1.
///   The old 45% opacity gave about 1.5:1 in light and 1.3:1 in dark.
/// - `isLoading`: keeps the enabled look and ignores taps.
public struct KitButtonStyle: PrimitiveButtonStyle {
    let kind: PrimaryButton.Kind
    let isLoading: Bool

    public init(kind: PrimaryButton.Kind = .primary, isLoading: Bool = false) {
        self.kind = kind
        self.isLoading = isLoading
    }

    public func makeBody(configuration: Configuration) -> some View {
        Chrome(configuration: configuration, kind: kind, isLoading: isLoading)
    }

    private struct Chrome: View {
        let configuration: PrimitiveButtonStyleConfiguration
        let kind: PrimaryButton.Kind
        let isLoading: Bool
        @Environment(\.kitAccent) private var accent
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.dynamicTypeSize) private var typeSize

        var body: some View {
            let disabled = !isEnabled && !isLoading
            let glass = kind == .primary && !disabled
            let button = Button(role: configuration.role) {
                if !isLoading { configuration.trigger() }
            } label: {
                configuration.label
                    // Quiet actions ("Not now", "Maybe later") at body weight, so they never compete
                    // with the primary action's headline.
                    .font(kind == .quiet ? Tokens.Typo.body : Tokens.Typo.headline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(labelColor(disabled: disabled))
                    .tint(labelColor(disabled: disabled))
                    // Glass sizes itself (`.large` is taller than 44 pt); a label minimum on top of its
                    // insets made it about 74 pt. The flat styles carry the 44 pt minimum themselves.
                    .frame(maxWidth: kind == .quiet ? nil : .infinity, minHeight: glass ? nil : Tokens.Space.touch)
            }
            if glass {
                button
                    .buttonStyle(.glassProminent)
                    .tint(accent.fill)
                    .controlSize(.large)
                    // A wrapped two-line label in a capsule becomes a fat pill; a rounded rectangle holds it.
                    .buttonBorderShape(typeSize.isAccessibilitySize
                                       ? .roundedRectangle(radius: Tokens.Radius.glass) : .capsule)
            } else {
                button.buttonStyle(Flat(kind: kind, disabled: disabled))
            }
        }

        private func labelColor(disabled: Bool) -> Color {
            if disabled { return Tokens.Palette.ink3 }
            switch kind {
            case .primary: return accent.on
            case .secondary: return Tokens.Palette.ink
            // Ink, not the accent: the accent is for the primary action and the current selection only.
            case .quiet: return Tokens.Palette.ink2
            }
        }
    }

    /// Secondary, quiet, and every disabled button.
    private struct Flat: ButtonStyle {
        let kind: PrimaryButton.Kind
        let disabled: Bool

        func makeBody(configuration: Configuration) -> some View {
            FlatBody(configuration: configuration, kind: kind, disabled: disabled)
        }
    }

    private struct FlatBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: PrimaryButton.Kind
        let disabled: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.dynamicTypeSize) private var typeSize

        var body: some View {
            // Capsules, like the glass primary: one button shape, and a disabled primary keeps the glass
            // button's outline, so nothing jumps when it enables. Rounded rectangles at accessibility sizes.
            if typeSize.isAccessibilitySize {
                chrome(RoundedRectangle(cornerRadius: Tokens.Radius.glass, style: .continuous))
            } else {
                chrome(Capsule())
            }
        }

        private func chrome(_ shape: some InsettableShape) -> some View {
            let filled = kind != .quiet
            return configuration.label
                .padding(.horizontal, filled ? Tokens.Space.md : Tokens.Space.xs)
                .padding(.vertical, filled ? Tokens.Space.xxs : 0)
                .background(filled ? (disabled ? Tokens.Palette.soft : Tokens.Palette.sheet) : .clear, in: shape)
                .overlay {
                    if filled {
                        shape.strokeBorder(Tokens.Palette.line, lineWidth: Tokens.Stroke.border)
                    }
                }
                .overlay {
                    // Pressed state: an ink wash, so it reads without any motion.
                    shape.fill(Tokens.Palette.ink.opacity(configuration.isPressed ? 0.12 : 0))
                }
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .animation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
                .contentShape(shape)
        }
    }
}

/// The kit's press state for tappable cards (plan cards, quiz options): the card scales to 0.98 on
/// touch-down on the Tokens curve, so every card answers a finger the same way. No scale under
/// Reduce Motion; the card's own selected state still shows.
public struct KitPressStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Pressed(configuration: configuration)
    }

    private struct Pressed: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .animation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion),
                           value: configuration.isPressed)
        }
    }
}

#Preview("PrimaryButton") {
    VStack(spacing: Tokens.Space.sm) {
        PrimaryButton("Start free trial") {}
        PrimaryButton("Processing", isLoading: true) {}
        PrimaryButton("Unavailable") {}.disabled(true)
        PrimaryButton("Edit plan", kind: .secondary) {}
        PrimaryButton("Edit plan", kind: .secondary) {}.disabled(true)
        PrimaryButton("Restore purchases", kind: .quiet) {}
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity)
    .kitRoot()
}
