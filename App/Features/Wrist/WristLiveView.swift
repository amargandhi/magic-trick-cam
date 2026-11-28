//  WristLiveView.swift
//  Watch check: is the Watch live, its wrist angles, and the last gesture it sent.
//  Opens from Home, or directly with `./scripts/run.sh -screen wrist`.

import SwiftUI

extension LaunchScreen { static let wrist: LaunchScreen = "wrist" }

struct WristLiveView: View {
    @Environment(WatchLink.self) private var link
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let status = link.status(at: context.date)
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                        statusLine(status)
                        if status == .live || status == .demo {
                            readings
                        } else {
                            setup(status)
                        }
                        demoToggle(status)
                    }
                    .padding(Tokens.Space.md)
                    .frame(maxWidth: Tokens.Space.readingWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
            .background(Tokens.Palette.paper)
            .navigationTitle("Watch check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Label("Done", systemImage: "checkmark") }
                }
            }
        }
        .sensoryFeedback(Tokens.Haptic.press, trigger: link.lastGesture?.id)
        .renderSignal(.wrist)
    }

    // MARK: Parts

    private func statusLine(_ status: WatchLink.Status) -> some View {
        Label(statusText(status), systemImage: statusSymbol(status))
            .font(Tokens.Typo.subhead)
            .foregroundStyle(Tokens.Palette.ink2)
            .accessibilityLabel("Status: \(statusText(status))")
    }

    private var readings: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.lg) {
            HStack(alignment: .top, spacing: Tokens.Space.md) {
                StatTile(label: "Hand lift", value: degreesText(link.latest?.elevation), unit: "°")
                StatTile(label: "Roll", value: degreesText(link.latest?.roll), unit: "°")
            }
            StatTile(label: "Last gesture", value: link.lastGesture?.gesture.title ?? "None yet",
                     note: lastGestureNote)
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                ForEach(WristGesture.triggers) { gesture in
                    HStack {
                        Label(gesture.title, systemImage: gesture.symbol)
                        Spacer()
                        Text(link.count(of: gesture).formatted())
                            .monospacedDigit()
                    }
                    .font(Tokens.Typo.subhead)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var lastGestureNote: String {
        guard let event = link.lastGesture else { return "Raise or turn your wrist, or tap the Watch" }
        let time = event.date.formatted(date: .omitted, time: .standard)
        return link.isDemo ? "Sample at \(time)" : "At \(time)"
    }

    private func setup(_ status: WatchLink.Status) -> some View {
        Text(setupText(status))
            .font(Tokens.Typo.prose)
            .foregroundStyle(Tokens.Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func demoToggle(_ status: WatchLink.Status) -> some View {
        if status == .demo {
            PrimaryButton("Stop sample data", systemImage: "stop", kind: .quiet) { link.setDemo(false) }
        } else if status != .live {
            PrimaryButton("Use sample data", systemImage: "waveform.path", kind: .secondary) { link.setDemo(true) }
                .accessibilityHint("Shows sample readings instead of your Watch")
        }
    }

    // MARK: Copy

    private func degreesText(_ radians: Double?) -> String {
        radians.map { Int(($0 * 180 / .pi).rounded()).formatted() } ?? "--"
    }

    private func statusText(_ status: WatchLink.Status) -> String {
        switch status {
        case .live: "Live from your Watch"
        case .demo: "Sample data, not your Watch"
        case .waiting: "Waiting for your Watch"
        case .appNotInstalled: "Watch app not installed"
        case .notPaired: "No Watch paired"
        case .unsupported: "Apple Watch isn't available here"
        }
    }

    private func statusSymbol(_ status: WatchLink.Status) -> String {
        switch status {
        case .live: "applewatch.radiowaves.left.and.right"
        case .demo: "waveform.path"
        case .waiting: "applewatch"
        case .appNotInstalled, .notPaired, .unsupported: "applewatch.slash"
        }
    }

    private func setupText(_ status: WatchLink.Status) -> String {
        switch status {
        case .waiting: "Open Magic Trick Cam on your Apple Watch and tap Start gestures. Readings appear here within a few seconds."
        case .appNotInstalled: "Install the Watch app from the Watch app on your iPhone, under Available Apps, or run the MagicTrickCamWatch scheme in Xcode."
        case .notPaired: "Pair an Apple Watch with this iPhone to see live readings."
        case .unsupported: "This device can't talk to an Apple Watch. Use sample data to try the screen."
        case .live, .demo: ""
        }
    }
}

#Preview {
    WristLiveView()
        .environment(WatchLink())
        .appRoot()
}
