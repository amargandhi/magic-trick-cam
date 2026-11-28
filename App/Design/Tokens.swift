//  Tokens.swift
//  The one source of truth for colour, type, spacing, shape, motion and haptics.
//  Rule: views never contain a hex value, a point size or a raw duration.

import SwiftUI
import UIKit

// MARK: - Accent (the single swappable value)

/// The one accent of the app. `fill` paints the primary action and the current
/// selection; `on` is the text/icon colour that sits on top of `fill`.
/// Dark values are re-picked lighter, not inverted.
public struct KitAccent: Hashable, Sendable {
    public let name: String
    public let fill: Color
    public let on: Color
    /// A low-strength wash of the accent for selected backgrounds.
    public let soft: Color

    public init(name: String, light: UInt32, dark: UInt32, onLight: UInt32 = 0xFFFFFF, onDark: UInt32 = 0x0C0E12,
                softLight: UInt32, softDark: UInt32) {
        self.name = name
        self.fill = Color(light: light, dark: dark)
        self.on = Color(light: onLight, dark: onDark)
        self.soft = Color(light: softLight, dark: softDark)
    }

    /// Violet from the app icon (its gradient runs #7547CC down to #210D45). The one accent of Magic Trick Cam.
    /// White on #6B3FC4 is 6.7:1; #0C0E12 on #A78BFA is 7.1:1; the fill on its own soft wash is 5.7:1 light, 6.2:1 dark.
    public static let violet = KitAccent(name: "Violet", light: 0x6B3FC4, dark: 0xA78BFA, softLight: 0xEFE9FB, softDark: 0x21163D)
    /// Blue on paper (ForkPlot "proof").
    public static let proof = KitAccent(name: "Proof", light: 0x2145A9, dark: 0x5787EF, softLight: 0xE7ECF8, softDark: 0x141E38)
    /// Raspberry on black (Editor Harness).
    public static let raspberry = KitAccent(name: "Raspberry", light: 0xC02B47, dark: 0xE8607A, softLight: 0xFBEAF0, softDark: 0x33121B)
    /// Deep teal (Neuromast).
    public static let teal = KitAccent(name: "Teal", light: 0x0F6E56, dark: 0x5DCAA5, softLight: 0xE1F5EE, softDark: 0x0B3B31)
}

public enum Tokens {

    // >>> Change this one line to re-skin the whole kit: .ink, .plum or .track (Design/Themes.swift). <<<
    public static let theme: KitTheme = .ink

    /// The theme's single accent. Override a subtree with `.kitAccent(_:)`.
    public static let accent: KitAccent = theme.accent

    // MARK: Colour

    /// Semantic colours, read from `Tokens.theme`. Ink and paper do 90% of the screen.
    public enum Palette {
        /// Page background (warm off-white / near-black).
        public static let paper = Tokens.theme.palette.paper
        /// Card and grouped surface.
        public static let sheet = Tokens.theme.palette.sheet
        /// Recessed fill: skeletons, tracks, pressed states.
        public static let soft = Tokens.theme.palette.soft
        /// Primary text.
        public static let ink = Tokens.theme.palette.ink
        /// Secondary text.
        public static let ink2 = Tokens.theme.palette.ink2
        /// Tertiary text and captions (still passes 4.5:1 on paper).
        public static let ink3 = Tokens.theme.palette.ink3
        /// Separators.
        public static let hair = Tokens.theme.palette.hair
        /// Control borders.
        public static let line = Tokens.theme.palette.line
        /// Good outcome. Always pair with a word or a shape.
        public static let positive = Tokens.theme.palette.positive
        /// Bad outcome. Always pair with a word or a shape.
        public static let negative = Tokens.theme.palette.negative
        /// AI actor tint.
        public static let agent = Tokens.theme.palette.agent
        /// Secondary information tint.
        public static let sense = Tokens.theme.palette.sense
    }

    // MARK: Type

    /// Three voices, never a fourth: sans for UI, serif for prose, and tabular figures for facts.
    /// The data styles are SF Pro with monospaced digits (`.monospacedDigit()`), not SF Mono: columns
    /// of numbers line up and digits roll in place, while prices and the words beside them ("£29.99
    /// per year", "4 of 7") keep normal letter spacing. SF Mono is kept for code only (`code`).
    /// Every style is a Dynamic Type text style, so it scales with the user's setting.
    public enum Typo {
        /// 34 serif medium. Screen headlines and pull text.
        public static let display = Font.system(.largeTitle, design: .serif, weight: .medium)
        /// 28 sans semibold.
        public static let title = Font.system(.title, design: .default, weight: .semibold)
        /// 22 serif medium. Card headlines.
        public static let titleSerif = Font.system(.title2, design: .serif, weight: .medium)
        /// 17 sans semibold.
        public static let headline = Font.system(.headline, design: .default, weight: .semibold)
        /// 17 sans regular. UI body.
        public static let body = Font.system(.body, design: .default, weight: .regular)
        /// 17 serif regular. Explanatory, human-readable text.
        public static let prose = Font.system(.body, design: .serif, weight: .regular)
        /// 15 sans regular.
        public static let subhead = Font.system(.subheadline, design: .default, weight: .regular)
        /// 13 sans regular.
        public static let caption = Font.system(.footnote, design: .default, weight: .regular)
        /// 11 sans medium. Small badges. Section labels use `.kitEyebrow()` (caption semibold, sentence case).
        public static let eyebrow = Font.system(.caption2, design: .default, weight: .medium)
        /// 28 sans medium, tabular digits. Hero numbers.
        public static let dataLarge = Font.system(.title, design: .default, weight: .medium).monospacedDigit()
        /// 17 sans medium, tabular digits. Prices and values.
        public static let data = Font.system(.body, design: .default, weight: .medium).monospacedDigit()
        /// 13 sans regular, tabular digits. Dates, counters, small facts.
        public static let dataSmall = Font.system(.footnote, design: .default, weight: .regular).monospacedDigit()
        /// 15 mono regular. Code-like strings only: type names, ids, file paths. Never prices or words.
        public static let code = Font.system(.subheadline, design: .monospaced, weight: .regular)
    }

    // MARK: Spacing (4pt grid)

    public enum Space {
        public static let xxs: CGFloat = 4
        public static let xs: CGFloat = 8
        public static let sm: CGFloat = 12
        /// Screen gutter.
        public static let md: CGFloat = 16
        /// Card padding.
        public static let lg: CGFloat = 24
        /// Section gap.
        public static let xl: CGFloat = 32
        public static let xxl: CGFloat = 48
        /// Widest comfortable reading column.
        public static let readingWidth: CGFloat = 720
        /// Minimum touch target (HIG).
        public static let touch: CGFloat = 44
    }

    // MARK: Shape

    /// One corner for everything people read or touch (8 pt, continuous), so cards, plan cards,
    /// options and controls look like one system. Capsules are for buttons; `glass` for floating glass.
    public enum Radius {
        /// Cards and panels. Same as `control`.
        public static let panel: CGFloat = 8
        /// Touch controls and plan cards.
        public static let control: CGFloat = 8
        /// Chart bars and loading placeholders: near-square.
        public static let mark: CGFloat = 2
        /// Floating Liquid Glass surfaces only.
        public static let glass: CGFloat = 20
    }

    public enum Stroke {
        /// Dividers.
        public static let hair: CGFloat = 0.5
        /// Card and control borders.
        public static let border: CGFloat = 1
        /// Selected border and bead rings.
        public static let selected: CGFloat = 1.5
    }

    // MARK: Motion

    /// One easing curve: cubic-bezier(.2, 0, 0, 1). Motion explains state.
    public enum Motion {
        public static let quick: Double = 0.2
        public static let base: Double = 0.3
        public static let slow: Double = 0.45
        /// Loop length for live-work indicators only.
        public static let pulse: Double = 1.5
        /// Delay between neighbours in an entrance (`kitStagger(index:)`).
        public static let stagger: Double = 0.04

        public static func curve(_ duration: Double = base) -> Animation {
            .timingCurve(0.2, 0, 0, 1, duration: duration)
        }

        /// The curve, or a short plain fade when Reduce Motion is on.
        public static func resolved(_ duration: Double = base, reduceMotion: Bool) -> Animation {
            reduceMotion ? .linear(duration: quick) : curve(duration)
        }
    }

    // MARK: Haptics

    /// Use with `.sensoryFeedback(Tokens.Haptic.select, trigger: value)`.
    public enum Haptic {
        /// Selection changed (plan, quiz answer).
        public static let select: SensoryFeedback = .selection
        /// A primary button was pressed.
        public static let press: SensoryFeedback = .impact(weight: .light)
        /// A step or purchase completed.
        public static let success: SensoryFeedback = .success
        public static let warning: SensoryFeedback = .warning
        public static let error: SensoryFeedback = .error
    }
}

// MARK: - Environment

public extension EnvironmentValues {
    /// The accent for this subtree. Defaults to `Tokens.accent`.
    @Entry var kitAccent: KitAccent = Tokens.accent
}

public extension View {
    /// Overrides the accent for a subtree (also sets the system tint).
    func kitAccent(_ accent: KitAccent) -> some View {
        environment(\.kitAccent, accent).tint(accent.fill)
    }

    /// Apply once at the root: paper background, ink text, accent tint, and the
    /// theme's preferred colour scheme (`nil` follows the system; Plum pins dark).
    func kitRoot(accent: KitAccent = Tokens.accent) -> some View {
        self
            .foregroundStyle(Tokens.Palette.ink)
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .kitAccent(accent)
            .preferredColorScheme(Tokens.theme.preferredScheme)
    }

    /// Small section label: caption semibold, ink2, sentence case as written. No tracking and no
    /// uppercasing (tracked all-caps eyebrows are a banned pattern).
    func kitEyebrow(_ color: Color = Tokens.Palette.ink2) -> some View {
        self
            .font(Tokens.Typo.caption.weight(.semibold))
            .foregroundStyle(color)
    }

    /// Flat surface: sheet fill, hairline border, `Radius.panel` corners, no shadow.
    func kitPanel(radius: CGFloat = Tokens.Radius.panel, fill: Color = Tokens.Palette.sheet) -> some View {
        self
            .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Tokens.Palette.hair, lineWidth: Tokens.Stroke.border)
            }
    }
}

// MARK: - Entrance

public extension View {
    /// The kit's one entrance: fades in and rises `Space.xs` on the Tokens curve, `Motion.stagger` after
    /// the previous item. Use it on rows that arrive together (options, plan cards, benefits). Off under
    /// Reduce Motion: the view is simply there. Layout is never affected.
    func kitStagger(index: Int) -> some View {
        modifier(KitStagger(index: index))
    }
}

private struct KitStagger: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let visible = shown || reduceMotion
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : Tokens.Space.xs)
            .onAppear {
                guard !shown, !reduceMotion else { return }
                withAnimation(Tokens.Motion.curve().delay(Double(max(index, 0)) * Tokens.Motion.stagger)) {
                    shown = true
                }
            }
    }
}

/// A hairline rule.
public struct Hairline: View {
    private let axis: Axis
    public init(_ axis: Axis = .horizontal) { self.axis = axis }
    public var body: some View {
        Rectangle()
            .fill(Tokens.Palette.hair)
            .frame(width: axis == .vertical ? Tokens.Stroke.border : nil,
                   height: axis == .horizontal ? Tokens.Stroke.border : nil)
            .accessibilityHidden(true)
    }
}

// MARK: - Status bead (state is never colour alone)

/// Small status glyph with a distinct shape per state.
public struct Bead: View {
    public enum Kind: Sendable { case filled, ring, dashed, check }
    private let kind: Kind
    private let color: Color?
    private let size: CGFloat
    @Environment(\.kitAccent) private var accent

    public init(_ kind: Kind, color: Color? = nil, size: CGFloat = 20) {
        self.kind = kind
        self.color = color
        self.size = size
    }

    public var body: some View {
        let tint = color ?? accent.fill
        ZStack {
            switch kind {
            case .filled:
                Circle().fill(tint)
                Circle().fill(accent.on).frame(width: size * 0.3, height: size * 0.3)
            case .ring:
                // ink3, not line: an unselected radio must stay visible (line on sheet is about 1.4:1;
                // ink3 on sheet is 5.50 light, 6.75 dark).
                Circle().strokeBorder(Tokens.Palette.ink3, lineWidth: Tokens.Stroke.selected)
            case .dashed:
                Circle().strokeBorder(Tokens.Palette.ink3, style: StrokeStyle(lineWidth: Tokens.Stroke.selected, dash: [3, 3]))
            case .check:
                Circle().fill(tint)
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(accent.on)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Colour plumbing

public nonisolated extension Color {
    /// A colour with explicit light and dark values, as 0xRRGGBB.
    /// Nonisolated and @Sendable: UIKit resolves dynamic colours on SwiftUI's async render thread, and a
    /// MainActor-inferred closure traps there (`_dispatch_assert_queue_fail`) under MainActor default isolation.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { @Sendable traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private nonisolated extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: 1)
    }
}

#Preview("Tokens") {
    ScrollView {
        VStack(alignment: .leading, spacing: Tokens.Space.md) {
            Text("Palette").kitEyebrow()
            Text("Paper and ink").font(Tokens.Typo.display)
            Text("Serif explains. Sans operates.").font(Tokens.Typo.prose).foregroundStyle(Tokens.Palette.ink2)
            Text("£39.99 · 2026-11-28").font(Tokens.Typo.data)
            HStack(spacing: Tokens.Space.sm) {
                Bead(.filled); Bead(.ring); Bead(.dashed); Bead(.check)
            }
            Hairline()
        }
        .padding(Tokens.Space.md)
    }
    .kitRoot()
}

// MARK: - Camera (Magic Trick Cam)

public extension Tokens.Palette {
    /// The record control, and nothing else. Camera red, re-picked brighter for dark.
    static let record = Color(light: 0xD92D20, dark: 0xFF453A)
    /// Background swatches in the What step: each virtual background in its own colour (content, not chrome).
    static let swatchCurtain = Color(light: 0x7A1F2B, dark: 0x7A1F2B)
    static let swatchNight = Color(light: 0x141B3C, dark: 0x1B2450)
    static let swatchSpotlight = Color(light: 0x3A342A, dark: 0x3A342A)
    static let swatchStudio = Color(light: 0x8C8F94, dark: 0x6F7277)
    /// The symbol on a background swatch.
    static let onSwatch = Color(light: 0xFFFFFF, dark: 0xFFFFFF)
    /// The ground of a grouped sheet, so a custom step matches the list steps beside it.
    static let ground = Color(uiColor: .systemGroupedBackground)
}
