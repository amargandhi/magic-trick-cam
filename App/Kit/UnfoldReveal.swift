//  UnfoldReveal.swift
//  `primary` alone when the space is compact; `primary` and `detail` side by side when it is wide.
//
//  Layout comes from the horizontal size class and the container's own width, nothing else. The two
//  panes are equal, so on an open iPhone Duo the divider sits on the fold. `primary` keeps one identity
//  in both arrangements, so its state (selection, scroll, text fields) survives folding and unfolding.
//  Keep what the detail shows in the caller's state, as `detail` leaves the tree when compact.
//
//  iOS 27.1+: `onHingeChange` drives one effect on the detail pane, and never the layout. While the
//  hinge is partly open the pane is slightly faded and shifted towards the fold, following the angle;
//  fully open (or no hinge) it settles. Opacity never goes below 0.55, so the pane cannot get stuck
//  invisible. Reduce Motion keeps the fade and drops the shift.
//  Not measured: the angle range the hinge reports. The effect assumes 90° to 180° while partly open.
//
//  Sizes to its content, so it can sit in a ScrollView. Give it the padding you want around it.

import SwiftUI

public extension EnvironmentValues {
    /// `true` inside an `UnfoldReveal` that is showing its detail pane. Use it in `primary` to drop
    /// disclosure chevrons, or to skip a push that the detail pane already covers.
    @Entry var unfoldShowsDetail: Bool = false
}

public struct UnfoldReveal<Primary: View, Detail: View>: View {
    private let forced: Bool?
    private let minWidth: CGFloat
    private let spacing: CGFloat
    private let primary: Primary
    private let detail: Detail
    @State private var width: CGFloat?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - isWide: force one arrangement (demos and previews). `nil` adapts.
    ///   - minWidth: below this width the detail pane is never shown, whatever the size class.
    ///   - spacing: the gap between the panes; the divider sits in the middle of it.
    public init(isWide: Bool? = nil,
                minWidth: CGFloat = 600,
                spacing: CGFloat = Tokens.Space.xl,
                @ViewBuilder primary: () -> Primary,
                @ViewBuilder detail: () -> Detail) {
        self.forced = isWide
        self.minWidth = minWidth
        self.spacing = spacing
        self.primary = primary()
        self.detail = detail()
    }

    private var isWide: Bool {
        if let forced { return forced }
        // Before the first measurement only the size class is known.
        return horizontalSizeClass != .compact && (width ?? .infinity) >= minWidth
    }

    public var body: some View {
        let wide = isWide
        HStack(alignment: .top, spacing: 0) {
            primary
                .padding(.trailing, wide ? spacing / 2 : 0)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            if wide {
                detail
                    .padding(.leading, spacing / 2)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .modifier(HingeRevealEffect())
                    .overlay(alignment: .leading) { Hairline(.vertical) }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: -Tokens.Space.md)))
            }
        }
        .environment(\.unfoldShowsDetail, wide)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { new in
            width = new
        }
        // Nothing animates on the first measurement; after that, the pane arrives on the kit curve.
        .animation(width == nil ? nil : Tokens.Motion.resolved(Tokens.Motion.slow, reduceMotion: reduceMotion), value: wide)
    }
}

/// Effects only: the hinge fades and nudges the detail pane. It never picks the arrangement.
private struct HingeRevealEffect: ViewModifier {
    /// 0 at the start of the reveal, 1 when settled.
    @State private var reveal = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content
                .opacity(0.55 + 0.45 * reveal)
                .offset(x: reduceMotion ? 0 : -Tokens.Space.md * (1 - reveal))
                .onHingeChange { _, context in
                    if let hinge = context.hinge, hinge.status == .partiallyOpen {
                        // Follows the hand directly: no animation while the angle is changing.
                        reveal = min(max((hinge.angle.degrees - 90) / 90, 0), 1)
                    } else {
                        // Fully open, closed, or no hinge at all: settle.
                        withAnimation(Tokens.Motion.resolved(Tokens.Motion.slow, reduceMotion: reduceMotion)) {
                            reveal = 1
                        }
                    }
                }
        } else {
            content
        }
    }
}

#Preview("UnfoldReveal") {
    @Previewable @State var wide = true
    @Previewable @State var selection = "Morning"

    VStack(alignment: .leading, spacing: Tokens.Space.md) {
        Toggle("Wide", isOn: $wide).font(Tokens.Typo.body)
        UnfoldReveal(isWide: wide) {
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                ForEach(["Morning", "Midday", "Evening"], id: \.self) { name in
                    PrimaryButton(name, systemImage: selection == name ? "checkmark" : nil, kind: .secondary) {
                        selection = name
                    }
                    .accessibilityAddTraits(selection == name ? .isSelected : [])
                }
            }
        } detail: {
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Text("Detail").kitEyebrow()
                Text(selection).font(Tokens.Typo.titleSerif)
                Text("The selection is the caller's state, so it is the same before and after the fold.")
                    .font(Tokens.Typo.prose)
                    .foregroundStyle(Tokens.Palette.ink2)
            }
        }
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .kitRoot()
}
