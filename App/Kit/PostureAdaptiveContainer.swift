//  PostureAdaptiveContainer.swift
//  One container, three layouts:
//    .compact  — a single scrolling column (outer screen, any narrow window)
//    .twoPane  — primary and secondary side by side in a wide window
//    .tabletop — primary on top, secondary below when the device is half open
//
//  Size class and container geometry select the layout.
//  - iOS 27.1 and later: the panes sit in a SwiftUI `ArrangementView` with the
//    `.split` style, and `.tabletop` is chosen only when the container's
//    GeometryProxy reports an active `.division` reserved region (the fold)
//    that is wider than it is tall. No window-proportion guess.
//  - Earlier versions: an AnyLayout stack, with the window-proportion heuristic
//    (`PostureRules.tabletopHeights`) as the tabletop fallback.
//  Hinge updates (`onHingeChange`) only shade the divider. They never pick a layout.
//
//  `ArrangementView`, `arrangementViewStyle(_:)`, `SplitArrangementViewStyle.axes(_:)`,
//  `ReservedRegion` and `GeometryProxy.reservedRegions(kind:options:layoutDirectionBehavior:)`
//  are confirmed in iPhoneSimulator27.2.sdk (SwiftUICore), all iOS 27.1+. Type-checked
//  only; not yet run on a half-open device.
//  Apple: keep `ArrangementView` out of ScrollView, List and NavigationSplitView, and keep
//  navigation containers out of it. So don't put this container in a scroll view, and
//  don't put a NavigationStack in its slots.

import SwiftUI

public enum PostureLayout: String, Sendable, CaseIterable {
    case compact, twoPane, tabletop
}

/// The hinge state, mirrored from `DeviceHinge.Status` so it can be stored on any OS version.
public enum HingePosture: String, Sendable {
    /// No hinge, or the OS does not report one.
    case unknown
    case closed, halfOpen, open
}

public struct PostureRules: Equatable, Sendable {
    /// Below this width the layout is always a single column.
    public var twoPaneMinWidth: CGFloat = 600
    /// Fallback before iOS 27.1 only: heights at which a wide landscape window
    /// splits into top and bottom panes. A guess from proportions, not the fold.
    public var tabletopHeights: ClosedRange<CGFloat> = 440...700
    /// A compact window shorter than this is short (the closed iPhone Duo is 678 pt): screens with a
    /// sticky footer switch to a layout that keeps the price and the CTA above the fold.
    public var shortHeight: CGFloat = 720

    public init() {}

    /// A single-column window too short for a tall hero above a sticky footer.
    public func isShort(_ size: CGSize, horizontalSizeClass: UserInterfaceSizeClass? = nil) -> Bool {
        let singleColumn = horizontalSizeClass == .compact || size.width < twoPaneMinWidth
        return singleColumn && size.height < shortHeight
    }

    /// Before iOS 27.1. Infers tabletop from window proportions.
    public func layout(for size: CGSize, horizontalSizeClass: UserInterfaceSizeClass? = nil) -> PostureLayout {
        guard horizontalSizeClass != .compact, size.width >= twoPaneMinWidth else { return .compact }
        return size.width > size.height && tabletopHeights.contains(size.height) ? .tabletop : .twoPane
    }

    /// iOS 27.1 and later. `activeDivisions` are the frames of the active `.division`
    /// reserved regions from `GeometryProxy.reservedRegions(kind: .division)`: the fold,
    /// reported while the device is half open. A crease wider than it is tall means
    /// tabletop (top and bottom panes). Otherwise the panes sit side by side.
    public func layout(for size: CGSize, horizontalSizeClass: UserInterfaceSizeClass? = nil,
                       activeDivisions: [CGRect]) -> PostureLayout {
        guard horizontalSizeClass != .compact, size.width >= twoPaneMinWidth else { return .compact }
        return activeDivisions.contains { $0.width > $0.height } ? .tabletop : .twoPane
    }

    @available(*, deprecated, message: "Use layout(for:horizontalSizeClass:).")
    public func layout(for size: CGSize, hinge _: HingePosture) -> PostureLayout {
        layout(for: size)
    }
}

public extension EnvironmentValues {
    /// The layout chosen by the nearest `PostureAdaptiveContainer`.
    @Entry var postureLayout: PostureLayout = .compact
    /// Legacy environment value. The container keeps live hinge state within the divider effect.
    @Entry var hingePosture: HingePosture = .unknown
}

public struct PostureAdaptiveContainer<Primary: View, Secondary: View, Footer: View>: View {
    private let rules: PostureRules
    private let override: PostureLayout?
    private let primary: Primary
    private let secondary: Secondary
    private let footer: Footer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - layout: force a layout (demos and previews). `nil` adapts automatically.
    ///   - primary: what the user looks at (hero, question, media).
    ///   - secondary: what the user acts on (choices, details, controls).
    ///   - footer: the action bar. Pinned to the bottom in compact; ends the secondary pane otherwise.
    public init(layout: PostureLayout? = nil,
                rules: PostureRules = PostureRules(),
                @ViewBuilder primary: () -> Primary,
                @ViewBuilder secondary: () -> Secondary,
                @ViewBuilder footer: () -> Footer) {
        self.override = layout
        self.rules = rules
        self.primary = primary()
        self.secondary = secondary()
        self.footer = footer()
    }

    public var body: some View {
        GeometryReader { proxy in
            let layout = resolvedLayout(proxy)
            Group {
                if layout == .compact {
                    compact
                } else {
                    split(layout)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .environment(\.postureLayout, layout)
            .animation(Tokens.Motion.resolved(Tokens.Motion.slow, reduceMotion: reduceMotion), value: layout)
        }
    }

    private func resolvedLayout(_ proxy: GeometryProxy) -> PostureLayout {
        if let override { return override }
        if #available(iOS 27.1, *) {
            // The system reports the fold as a `.division` reserved region; it is active when half open.
            let folds = proxy.reservedRegions(kind: .division).filter(\.isActive).map(\.frame)
            return rules.layout(for: proxy.size, horizontalSizeClass: horizontalSizeClass, activeDivisions: folds)
        }
        return rules.layout(for: proxy.size, horizontalSizeClass: horizontalSizeClass)
    }

    private var compact: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                primary
                secondary
            }
            .padding(Tokens.Space.md)
            .frame(maxWidth: Tokens.Space.readingWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { footerBar }
    }

    @ViewBuilder private func split(_ layout: PostureLayout) -> some View {
        if #available(iOS 27.1, *) {
            // The system places the split at the fold and keeps both panes clear of it.
            // Axes follow HStack / VStack: `.vertical` stacks top and bottom (tabletop),
            // `.horizontal` sits side by side. Changing only the style keeps one identity,
            // so moving between two-pane and tabletop keeps scroll position and state.
            let axes: Axis.Set = layout == .tabletop ? .vertical : .horizontal
            ArrangementView {
                primaryPane
            } secondary: {
                secondaryPane
                    .overlay(alignment: layout == .tabletop ? .top : .leading) { divider(layout) }
            }
            .arrangementViewStyle(.split.axes(axes))
        } else {
            stackedSplit(layout)
        }
    }

    // Before iOS 27.1. HStack and VStack share one identity through AnyLayout, so
    // moving between two-pane and tabletop keeps scroll position and state.
    private func stackedSplit(_ layout: PostureLayout) -> some View {
        let stack = layout == .tabletop
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        return stack {
            primaryPane
            divider(layout)
            secondaryPane
        }
    }

    private var primaryPane: some View {
        ScrollView {
            primary
                .padding(Tokens.Space.lg)
                .frame(maxWidth: Tokens.Space.readingWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // The footer ends the secondary pane, so in tabletop it sits on the lower half, away from the fold.
    private var secondaryPane: some View {
        VStack(spacing: 0) {
            ScrollView {
                secondary
                    .padding(Tokens.Space.lg)
                    .frame(maxWidth: Tokens.Space.readingWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            footerBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func divider(_ layout: PostureLayout) -> some View {
        Hairline(layout == .tabletop ? .horizontal : .vertical)
            .modifier(HingeCreaseEffect())
    }

    @ViewBuilder private var footerBar: some View {
        if Footer.self != EmptyView.self {
            // The rule spans the same column as the footer and the content above it, edge to edge of
            // that column, so it never stops at the safe-area edge in mid-air.
            VStack(spacing: Tokens.Space.sm) {
                Hairline()
                footer
            }
            .padding(.horizontal, Tokens.Space.md)
            .padding(.bottom, Tokens.Space.sm)
            .frame(maxWidth: Tokens.Space.readingWidth)
            .frame(maxWidth: .infinity)
            .background(Tokens.Palette.paper)
        }
    }
}

public extension PostureAdaptiveContainer where Footer == EmptyView {
    init(layout: PostureLayout? = nil,
         rules: PostureRules = PostureRules(),
         @ViewBuilder primary: () -> Primary,
         @ViewBuilder secondary: () -> Secondary) {
        self.init(layout: layout, rules: rules, primary: primary, secondary: secondary, footer: { EmptyView() })
    }
}

// Effects only: hinge state shades the divider and never changes the layout.
private struct HingeCreaseEffect: ViewModifier {
    @State private var isPartiallyOpen = false

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content
                .shadow(color: Tokens.Palette.ink.opacity(isPartiallyOpen ? 0.16 : 0),
                        radius: Tokens.Radius.mark)
                .onHingeChange { _, context in
                    isPartiallyOpen = context.hinge?.status == .partiallyOpen
                }
        } else {
            content
        }
    }
}

#Preview("PostureAdaptiveContainer") {
    @Previewable @State var forced: PostureLayout? = nil
    PostureAdaptiveContainer(layout: forced) {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Text("Primary").kitEyebrow()
            Text("What you look at").font(Tokens.Typo.display)
            Text("Resize the window, rotate, or fold the device. The panes follow.")
                .font(Tokens.Typo.prose).foregroundStyle(Tokens.Palette.ink2)
        }
    } secondary: {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Text("Secondary").kitEyebrow()
            Picker("Layout", selection: $forced) {
                Text("Auto").tag(PostureLayout?.none)
                ForEach(PostureLayout.allCases, id: \.self) { Text($0.rawValue).tag(PostureLayout?.some($0)) }
            }
            .pickerStyle(.segmented)
        }
    } footer: {
        PrimaryButton("Next") {}
    }
    .kitRoot()
}
