//  SkeletonShimmer.swift
//  Loading placeholders. A slow band of light crosses the shape while work is live;
//  under Reduce Motion the placeholder is static.

import SwiftUI

/// A placeholder block. Compose several to sketch the content that is loading.
public struct SkeletonBlock: View {
    private let width: CGFloat?
    private let height: CGFloat
    private let radius: CGFloat

    public init(width: CGFloat? = nil, height: CGFloat = Tokens.Space.md, radius: CGFloat = Tokens.Radius.mark) {
        self.width = width
        self.height = height
        self.radius = radius
    }

    public var body: some View {
        // A wash of ink, not `soft`: soft sat one step off the dark sheet and vanished. This is the same
        // wash as the kit's pressed state and close to the grey `.redacted(reason: .placeholder)` draws,
        // so skeleton blocks and redacted text read as one fill in light and dark.
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Tokens.Palette.ink.opacity(0.12))
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
            .shimmer()
            .accessibilityHidden(true)
    }
}

/// A ready-made card skeleton: eyebrow, headline, two lines.
public struct SkeletonCard: View {
    public init() {}
    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            SkeletonBlock(width: 72, height: Tokens.Space.xs)
            SkeletonBlock(width: 200, height: Tokens.Space.lg)
            SkeletonBlock()
            SkeletonBlock(width: 240)
        }
        .padding(Tokens.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitPanel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

private struct ShimmerModifier: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        if active && !reduceMotion {
            content
                .overlay {
                    GeometryReader { proxy in
                        LinearGradient(colors: [.clear, Tokens.Palette.sheet.opacity(0.7), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width * 0.6)
                            .offset(x: phase * proxy.size.width)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
                .onAppear {
                    phase = -1
                    // A loop is allowed here because it signals live work.
                    withAnimation(.linear(duration: Tokens.Motion.pulse).repeatForever(autoreverses: false)) {
                        phase = 1.4
                    }
                }
        } else {
            content
        }
    }
}

public extension View {
    /// Adds the shimmer band. Off under Reduce Motion.
    func shimmer(_ active: Bool = true) -> some View {
        modifier(ShimmerModifier(active: active))
    }

    /// Redacts real content into a shimmering placeholder while `isLoading` is true.
    func skeleton(_ isLoading: Bool) -> some View {
        self
            .redacted(reason: isLoading ? .placeholder : [])
            .shimmer(isLoading)
            .accessibilityLabel(Text("Loading"), isEnabled: isLoading)
            .animation(Tokens.Motion.curve(), value: isLoading)
    }
}

#Preview("SkeletonShimmer") {
    VStack(spacing: Tokens.Space.md) {
        SkeletonCard()
        StatTile(label: "Streak", value: "12", unit: "days").skeleton(true)
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity)
    .kitRoot()
}
