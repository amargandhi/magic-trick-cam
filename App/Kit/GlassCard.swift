//  GlassCard.swift
//  A card with two surfaces: `.glass` (Liquid Glass, for layers that float over
//  content) and `.sheet` (flat hairline panel, the default for in-flow content).

import SwiftUI

public struct GlassCard<Content: View>: View {
    public enum Surface: Sendable {
        /// Liquid Glass. Use only for floating layers: bars, overlays, cards over imagery.
        case glass
        /// Flat sheet with a hairline border. Use for content in the scroll flow.
        case sheet
    }

    private let surface: Surface
    /// A faint accent tint. Only for a glass layer that carries the screen's selected or primary state;
    /// never for decoration.
    private let tinted: Bool
    private let interactive: Bool
    private let padding: CGFloat
    private let content: Content
    @Environment(\.kitAccent) private var accent

    public init(_ surface: Surface = .glass,
                tinted: Bool = false,
                interactive: Bool = false,
                padding: CGFloat = Tokens.Space.lg,
                @ViewBuilder content: () -> Content) {
        self.surface = surface
        self.tinted = tinted
        self.interactive = interactive
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let padded = content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
        switch surface {
        case .glass:
            // SDK: View.glassEffect(_:in:) and Glass.tint/.interactive (iOS 26).
            // The system swaps glass for an opaque material under Reduce Transparency.
            padded.glassEffect(
                Glass.regular.tint(tinted ? accent.fill.opacity(0.18) : nil).interactive(interactive),
                in: RoundedRectangle(cornerRadius: Tokens.Radius.glass, style: .continuous)
            )
        case .sheet:
            padded.kitPanel(fill: tinted ? accent.soft : Tokens.Palette.sheet)
        }
    }
}

#Preview("GlassCard") {
    ZStack {
        Tokens.Palette.soft.ignoresSafeArea()
        // SDK: GlassEffectContainer lets neighbouring glass shapes blend (iOS 26).
        GlassEffectContainer(spacing: Tokens.Space.md) {
            VStack(spacing: Tokens.Space.md) {
                GlassCard {
                    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                        Text("Floating").kitEyebrow()
                        Text("Glass sits above content").font(Tokens.Typo.titleSerif)
                    }
                }
                GlassCard(.sheet) {
                    Text("Sheet sits in the flow").font(Tokens.Typo.headline)
                }
            }
            .padding(Tokens.Space.md)
        }
    }
}
