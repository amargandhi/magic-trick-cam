//  Themes.swift
//  Three complete, swappable visual identities. Each has a light AND a dark value
//  for every semantic colour, and exactly one accent.
//
//  Select a theme in ONE line, in Tokens.swift:
//      public static let theme: KitTheme = .ink      // or .plum, .track
//  `Tokens.Palette.*` and `Tokens.accent` read from it, so every component re-skins.
//  `.kitRoot()` also applies the theme's preferred colour scheme (Plum is dark-first).
//
//  Fonts stay system styles (serif via `.serif`, tabular figures via `.monospacedDigit()`, SF Mono
//  for code only); see Tokens.Typo.
//
//  Contrast is WCAG 2.x relative-luminance ratio, computed for every text colour on
//  `paper`, `sheet` and `soft`. Target: at least 4.5:1 everywhere text can sit.
//  Lowest ratio in the whole file is 4.68 (ink3 on soft, light). Tables are beside each theme.
//  `hair` and `line` are structure, not text, and are intentionally quiet.

import SwiftUI

// MARK: - Palette

/// Every semantic colour of a theme. Field meanings match `Tokens.Palette`.
public struct KitPalette: Hashable, Sendable {
    /// Page background.
    public let paper: Color
    /// Card and grouped surface.
    public let sheet: Color
    /// Recessed fill: skeletons, tracks, pressed states.
    public let soft: Color
    /// Primary text.
    public let ink: Color
    /// Secondary text.
    public let ink2: Color
    /// Tertiary text and captions.
    public let ink3: Color
    /// Separators.
    public let hair: Color
    /// Control borders.
    public let line: Color
    /// Good outcome. Always pair with a word or a shape.
    public let positive: Color
    /// Bad outcome. Always pair with a word or a shape.
    public let negative: Color
    /// AI actor tint.
    public let agent: Color
    /// Secondary information tint.
    public let sense: Color

    /// Each argument is a `(light, dark)` pair of 0xRRGGBB values.
    public init(paper: (UInt32, UInt32), sheet: (UInt32, UInt32), soft: (UInt32, UInt32),
                ink: (UInt32, UInt32), ink2: (UInt32, UInt32), ink3: (UInt32, UInt32),
                hair: (UInt32, UInt32), line: (UInt32, UInt32),
                positive: (UInt32, UInt32), negative: (UInt32, UInt32),
                agent: (UInt32, UInt32), sense: (UInt32, UInt32)) {
        self.paper = Color(light: paper.0, dark: paper.1)
        self.sheet = Color(light: sheet.0, dark: sheet.1)
        self.soft = Color(light: soft.0, dark: soft.1)
        self.ink = Color(light: ink.0, dark: ink.1)
        self.ink2 = Color(light: ink2.0, dark: ink2.1)
        self.ink3 = Color(light: ink3.0, dark: ink3.1)
        self.hair = Color(light: hair.0, dark: hair.1)
        self.line = Color(light: line.0, dark: line.1)
        self.positive = Color(light: positive.0, dark: positive.1)
        self.negative = Color(light: negative.0, dark: negative.1)
        self.agent = Color(light: agent.0, dark: agent.1)
        self.sense = Color(light: sense.0, dark: sense.1)
    }
}

// MARK: - Theme

/// A complete identity: neutrals, semantic colours, the single accent, and the
/// colour scheme the theme is designed around.
public struct KitTheme: Hashable, Sendable {
    public let name: String
    public let palette: KitPalette
    /// The one accent. Never add a second.
    public let accent: KitAccent
    /// `nil` follows the system. `.dark` for a dark-first identity.
    public let preferredScheme: ColorScheme?

    public init(name: String, palette: KitPalette, accent: KitAccent, preferredScheme: ColorScheme? = nil) {
        self.name = name
        self.palette = palette
        self.accent = accent
        self.preferredScheme = preferredScheme
    }

    /// The same theme, but following the system light/dark setting.
    public func followingSystem() -> KitTheme {
        KitTheme(name: name, palette: palette, accent: accent, preferredScheme: nil)
    }

    public static let all: [KitTheme] = [.ink, .plum, .track]
}

// MARK: - (a) Ink: paper and ink, the icon's violet accent. The default.

//  Text contrast (ratio against paper / sheet / soft)
//  LIGHT  paper #F5F3F1  sheet #FFFFFF  soft #EFECE9
//    ink       #10141A   16.69  18.47  15.69
//    ink2      #44484E    8.31   9.20   7.82
//    ink3      #66696F    4.97   5.50   4.68
//    positive  #077649    5.13   5.68   4.83
//    negative  #B5302C    5.54   6.13   5.21
//    agent     #8949A3    5.35   5.92   5.03
//    sense     #126E83    5.29   5.86   4.98
//    accent    #6B3FC4    6.06   6.70   5.6
//    white on accent fill 6.70 · accent on accent.soft #EFE9FB 5.66
//  DARK   paper #0C0E12  sheet #15171B  soft #1E2125
//    ink       #ECE9E5   15.96  14.83  13.35
//    ink2      #BBBEC3   10.36   9.63   8.67
//    ink3      #9B9FA5    7.26   6.75   6.08
//    positive  #3DBE8B    8.22   7.64   6.88
//    negative  #E8605B    5.75   5.35   4.81
//    agent     #B57FD0    6.36   5.91   5.32
//    sense     #48ADC8    7.44   6.91   6.22
//    accent    #A78BFA    7.1    6.6    5.9
//    #0C0E12 on accent fill 7.1 · accent on accent.soft #21163D 6.2

public extension KitTheme {
    /// Paper and ink with the app icon's violet accent. Follows the system scheme.
    static let ink = KitTheme(
        name: "Ink",
        palette: KitPalette(
            paper: (0xF5F3F1, 0x0C0E12),
            sheet: (0xFFFFFF, 0x15171B),
            soft: (0xEFECE9, 0x1E2125),
            ink: (0x10141A, 0xECE9E5),
            ink2: (0x44484E, 0xBBBEC3),
            ink3: (0x66696F, 0x9B9FA5),
            hair: (0xE3E1DE, 0x202328),
            line: (0xD6D4D1, 0x2E3036),
            positive: (0x077649, 0x3DBE8B),
            negative: (0xB5302C, 0xE8605B),
            agent: (0x8949A3, 0xB57FD0),
            // Light value is ForkPlot's text variant; the old #2994AE was 3.19:1 on paper.
            sense: (0x126E83, 0x48ADC8)
        ),
        // Magic Trick Cam: the icon's violet, not ForkPlot's blue. One accent; red is for record only.
        accent: .violet
    )
}

// MARK: - (b) Plum: Editor Harness, dark-first, raspberry accent.

//  Neutrals are tinted towards plum (never grey) so the raspberry sits in its own family.
//  Brand raspberry #C02B47 is only 3.48:1 on the dark paper, so dark mode uses a
//  re-picked lighter raspberry, not the brand hex.
//  DARK (primary)   paper #0D080A  sheet #181012  soft #221418
//    ink       #F4EAED   16.89  15.90  15.10
//    ink2      #CDBCC2   10.95  10.31   9.79
//    ink3      #A69399    6.87   6.47   6.14
//    positive  #4CC196    8.88   8.36   7.94
//    negative  #F0825A    7.62   7.17   6.81   (orange-red, so it cannot be read as the accent)
//    agent     #B98AD6    7.26   6.84   6.49
//    sense     #58B4CC    8.35   7.86   7.46
//    accent    #EC6A84    6.59   6.21   5.89
//    #0D080A on accent fill 6.59 · accent on accent.soft #33121B 5.60
//  LIGHT  paper #F8F3F4  sheet #FFFFFF  soft #F0E7EA
//    ink       #1D0F14   16.91  18.57  15.32
//    ink2      #4F3F45    8.98   9.86   8.14
//    ink3      #716066    5.36   5.89   4.86
//    positive  #0B7350    5.34   5.86   4.84
//    negative  #A8321B    6.09   6.69   5.52
//    agent     #7D4A9E    5.71   6.28   5.18
//    sense     #126E83    5.33   5.86   4.83
//    accent    #C02B47    5.20   5.71   4.71
//    white on accent fill 5.71 · accent on accent.soft #FBEAF0 4.93

public extension KitAccent {
    /// Raspberry tuned for the plum ground (Editor Harness brand hex in light).
    static let plumRaspberry = KitAccent(name: "Raspberry", light: 0xC02B47, dark: 0xEC6A84,
                                         onLight: 0xFFFFFF, onDark: 0x0D080A,
                                         softLight: 0xFBEAF0, softDark: 0x33121B)
    /// "Bib": dimmed hi-vis yellow-green. Moss in light, chalky chartreuse in dark. Not neon.
    static let bib = KitAccent(name: "Bib", light: 0x4A6B00, dark: 0xC6D24A,
                               onLight: 0xFFFFFF, onDark: 0x0B0E0C,
                               softLight: 0xEDF1D3, softDark: 0x262B10)
}

public extension KitTheme {
    /// Near-black plum with a raspberry accent. Dark-first: `.kitRoot()` pins dark.
    /// Use `.plum.followingSystem()` to allow the light values.
    static let plum = KitTheme(
        name: "Plum",
        palette: KitPalette(
            paper: (0xF8F3F4, 0x0D080A),
            sheet: (0xFFFFFF, 0x181012),
            soft: (0xF0E7EA, 0x221418),
            ink: (0x1D0F14, 0xF4EAED),
            ink2: (0x4F3F45, 0xCDBCC2),
            ink3: (0x716066, 0xA69399),
            hair: (0xE8DCE0, 0x2A1B20),
            line: (0xDACBD0, 0x3B272D),
            positive: (0x0B7350, 0x4CC196),
            negative: (0xA8321B, 0xF0825A),
            agent: (0x7D4A9E, 0xB98AD6),
            sense: (0x126E83, 0x58B4CC)
        ),
        accent: .plumRaspberry,
        preferredScheme: .dark
    )
}

// MARK: - (c) Track: sporty, restrained. Cool chalk and ink, one "bib" signal.

//  Neutrals lean very slightly green-grey (track chalk, wet tarmac). The signal is a
//  dimmed yellow-green: not orange (the running-app cliché) and not volt neon.
//  LIGHT  paper #F2F3EF  sheet #FFFFFF  soft #E9EBE5
//    ink       #0F1412   16.69  18.60  15.48
//    ink2      #414743    8.54   9.51   7.92
//    ink3      #636964    5.04   5.62   4.68
//    positive  #0A7458    5.16   5.75   4.79   (blue-green, kept apart from the yellow-green accent)
//    negative  #B5302C    5.50   6.13   5.11
//    agent     #8949A3    5.31   5.92   4.93
//    sense     #126E83    5.26   5.86   4.88
//    accent    #4A6B00    5.55   6.19   5.15
//    white on accent fill 6.19 · accent on accent.soft #EDF1D3 5.34
//  DARK   paper #0B0E0C  sheet #141815  soft #1D221E
//    ink       #EBEDE6   16.44  15.19  13.69
//    ink2      #BABFB7   10.37   9.58   8.64
//    ink3      #99A097    7.23   6.69   6.02
//    positive  #45C3A0    8.84   8.17   7.36
//    negative  #E8605B    5.78   5.34   4.81
//    agent     #B57FD0    6.39   5.90   5.32
//    sense     #48ADC8    7.47   6.90   6.22
//    accent    #C6D24A   11.75  10.86   9.79
//    #0B0E0C on accent fill 11.75 · accent on accent.soft #262B10 8.86

public extension KitTheme {
    /// Chalk and ink with a dimmed hi-vis accent. Follows the system scheme; strongest in dark.
    static let track = KitTheme(
        name: "Track",
        palette: KitPalette(
            paper: (0xF2F3EF, 0x0B0E0C),
            sheet: (0xFFFFFF, 0x141815),
            soft: (0xE9EBE5, 0x1D221E),
            ink: (0x0F1412, 0xEBEDE6),
            ink2: (0x414743, 0xBABFB7),
            ink3: (0x636964, 0x99A097),
            hair: (0xDFE2DB, 0x1F2521),
            line: (0xD1D5CC, 0x2D342F),
            positive: (0x0A7458, 0x45C3A0),
            negative: (0xB5302C, 0xE8605B),
            agent: (0x8949A3, 0xB57FD0),
            sense: (0x126E83, 0x48ADC8)
        ),
        accent: .bib
    )
}

// MARK: - Environment

public extension EnvironmentValues {
    /// The active theme, for views that want its name or scheme. Defaults to `Tokens.theme`.
    /// Colours still come from `Tokens.Palette` and `\.kitAccent`.
    @Entry var kitTheme: KitTheme = Tokens.theme
}

// MARK: - Preview

private struct ThemeSwatch: View {
    let theme: KitTheme

    var body: some View {
        let p = theme.palette
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            Text(theme.name).font(Tokens.Typo.titleSerif).foregroundStyle(p.ink)
            Text("Serif explains. Sans operates.").font(Tokens.Typo.prose).foregroundStyle(p.ink2)
            Text("4:52 /km · 2026-11-28").font(Tokens.Typo.dataSmall).foregroundStyle(p.ink3)
            HStack(spacing: Tokens.Space.xs) {
                Text("Start")
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(theme.accent.on)
                    .padding(.horizontal, Tokens.Space.md)
                    .frame(minHeight: Tokens.Space.touch)
                    .background(theme.accent.fill, in: RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous))
                Text("Selected")
                    .font(Tokens.Typo.subhead)
                    .foregroundStyle(theme.accent.fill)
                    .padding(.horizontal, Tokens.Space.sm)
                    .frame(minHeight: Tokens.Space.touch)
                    .background(theme.accent.soft, in: RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous))
            }
            HStack(spacing: Tokens.Space.sm) {
                Text("Up").foregroundStyle(p.positive)
                Text("Down").foregroundStyle(p.negative)
                Text("Agent").foregroundStyle(p.agent)
                Text("Sense").foregroundStyle(p.sense)
            }
            .font(Tokens.Typo.caption)
        }
        .padding(Tokens.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.sheet, in: RoundedRectangle(cornerRadius: Tokens.Radius.panel, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Tokens.Radius.panel, style: .continuous)
                .strokeBorder(p.hair, lineWidth: Tokens.Stroke.border)
        }
        .padding(Tokens.Space.md)
        .background(p.paper)
    }
}

#Preview("Themes, light") {
    ScrollView {
        VStack(spacing: 0) {
            ForEach(KitTheme.all, id: \.name) { ThemeSwatch(theme: $0) }
        }
    }
    .preferredColorScheme(.light)
}

#Preview("Themes, dark") {
    ScrollView {
        VStack(spacing: 0) {
            ForEach(KitTheme.all, id: \.name) { ThemeSwatch(theme: $0) }
        }
    }
    .preferredColorScheme(.dark)
}
