//  CameraChrome.swift
//  Small pieces shared by the setup and perform screens, in the manner of a pro camera app: one red record
//  control, compact round icon buttons, and remote indicators that are an icon, a dot and one word.

import SwiftUI

/// The one red control in the app. A light ring around a red disc, like a camera shutter.
struct RecordButton: View {
    let label: String
    var hint: String = ""
    var isEnabled = true
    /// A small mark inside the red disc, such as the countdown length.
    var centreText: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(Tokens.Palette.ink, lineWidth: Layout.recordRing)
                Circle()
                    .fill(isEnabled ? Tokens.Palette.record : Tokens.Palette.ink3)
                    .frame(width: Layout.recordInner, height: Layout.recordInner)
                if let centreText {
                    Text(centreText)
                        .font(Tokens.Typo.data)
                        .fontWeight(.bold)
                        .foregroundStyle(Tokens.Palette.ink)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: Layout.recordButton, height: Layout.recordButton)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }
}

/// A round 44-point glass button holding one symbol.
struct CameraIconButton: View {
    let symbol: String
    let label: String
    var isOn = false
    let action: () -> Void
    @Environment(\.kitAccent) private var accent

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Tokens.Typo.headline)
                .foregroundStyle(isOn ? AnyShapeStyle(accent.fill) : AnyShapeStyle(Tokens.Palette.ink))
                .frame(width: Tokens.Space.touch, height: Tokens.Space.touch)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .cameraPanel(Circle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A remote in the status strip: its symbol, a state dot and one short word.
struct RemoteIndicator: View {
    let symbol: String
    let word: String
    let isLive: Bool
    let accessibilityText: String

    var body: some View {
        HStack(spacing: Tokens.Space.xxs) {
            Image(systemName: symbol)
                .font(Tokens.Typo.subhead)
            Circle()
                .fill(isLive ? Tokens.Palette.positive : Tokens.Palette.ink3)
                .frame(width: Layout.statusDot, height: Layout.statusDot)
            Text(word)
                .font(Tokens.Typo.eyebrow)
                .foregroundStyle(isLive ? Tokens.Palette.ink : Tokens.Palette.ink2)
                .fixedSize()
        }
        .frame(minHeight: Tokens.Space.touch)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

/// The Watch, as a remote indicator. Refreshes every second, because "live" goes stale with time.
struct WatchIndicator: View {
    @Environment(WatchLink.self) private var watch

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let status = watch.status(at: context.date)
            RemoteIndicator(
                symbol: WatchStatusChip.symbol(status),
                word: Self.word(status),
                isLive: status == .live || status == .demo,
                accessibilityText: "Watch: \(WatchStatusChip.text(status))"
            )
        }
    }

    static func word(_ status: WatchLink.Status) -> String {
        switch status {
        case .live: "Live"
        case .waiting: "Open app"
        case .notPaired: "Not paired"
        case .appNotInstalled: "No app"
        case .unsupported: "None"
        case .demo: "Demo"
        }
    }
}

/// The AirPods, as a remote indicator.
struct AirPodsIndicator: View {
    @Environment(HeadLink.self) private var head

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let status = head.status(at: context.date)
            RemoteIndicator(
                symbol: AirPodsStatusChip.symbol(status),
                word: Self.word(status),
                isLive: status == .live,
                accessibilityText: "AirPods: \(AirPodsStatusChip.text(status))"
            )
        }
    }

    static func word(_ status: HeadLink.Status) -> String {
        switch status {
        case .live: "Live"
        case .noHeadphones: "Off"
        case .notAuthorised: "No access"
        case .unsupported: "None"
        }
    }
}

extension StageCamera {
    var title: String {
        switch self {
        case .back: "Back"
        case .front: "Front"
        }
    }

    var symbol: String {
        switch self {
        case .back: "iphone.rear.camera"
        case .front: "person.crop.square"
        }
    }
}

extension View {
    /// A control panel over the camera: a dark scrim under Liquid Glass, so white text stays readable over a
    /// bright room or a light virtual background.
    func cameraPanel<S: Shape>(_ shape: S) -> some View {
        background(Tokens.Palette.paper.opacity(Layout.chromeScrim), in: shape)
            .glassEffect(in: shape)
    }

    /// Camera chrome stays dark over the stage in light and dark mode, like a pro camera app, so it reads
    /// over any room or virtual background. Sheets keep following the system.
    func cameraChrome() -> some View {
        environment(\.colorScheme, .dark)
    }
}
