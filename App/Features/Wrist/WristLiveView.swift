//  WristLiveView.swift
//  Live readings from the Apple Watch: heart rate, wrist motion and flicks.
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
            .navigationTitle("Apple Watch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Label("Done", systemImage: "checkmark") }
                }
            }
        }
        .sensoryFeedback(Tokens.Haptic.press, trigger: link.flickCount)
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
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                StatTile(label: "Heart rate", value: heartRateText, unit: "bpm",
                         note: link.latest?.heartRate == nil ? "First reading takes a few seconds" : nil)
                SparklineView(label: "Heart rate, last 30 seconds", values: link.heartRates, isHighlighted: true)
                    .frame(height: Layout.sparklineHeight)
            }
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                StatTile(label: "Wrist motion", value: (link.latest?.intensity ?? 0).formatted(.number.precision(.fractionLength(2))), unit: "g")
                SparklineView(label: "Wrist motion, last 30 seconds", values: link.intensities)
                    .frame(height: Layout.sparklineHeight)
            }
            StatTile(label: "Flicks", value: link.flickCount.formatted(), note: "Twist your wrist sharply")
        }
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
            PrimaryButton("Stop demo data", systemImage: "stop", kind: .quiet) { link.setDemo(false) }
        } else if status != .live {
            PrimaryButton("Use demo data", systemImage: "waveform.path.ecg", kind: .secondary) { link.setDemo(true) }
                .accessibilityHint("Shows sample readings instead of your Watch")
        }
    }

    // MARK: Copy

    private var heartRateText: String {
        link.latest?.heartRate.map { Int($0.rounded()).formatted() } ?? "--"
    }

    private func statusText(_ status: WatchLink.Status) -> String {
        switch status {
        case .live: "Live from your Watch"
        case .demo: "Demo data, not your Watch"
        case .waiting: "Waiting for your Watch"
        case .appNotInstalled: "Watch app not installed"
        case .notPaired: "No Watch paired"
        case .unsupported: "Apple Watch isn't available here"
        }
    }

    private func statusSymbol(_ status: WatchLink.Status) -> String {
        switch status {
        case .live: "applewatch.radiowaves.left.and.right"
        case .demo: "waveform.path.ecg"
        case .waiting: "applewatch"
        case .appNotInstalled, .notPaired, .unsupported: "applewatch.slash"
        }
    }

    private func setupText(_ status: WatchLink.Status) -> String {
        switch status {
        case .waiting: "Open Magic Trick Cam on your Apple Watch and tap Start. Readings appear here within a few seconds."
        case .appNotInstalled: "Install the Watch app from the Watch app on your iPhone, under Available Apps, or run the MagicTrickCamWatch scheme in Xcode."
        case .notPaired: "Pair an Apple Watch with this iPhone to see live readings."
        case .unsupported: "This device can't talk to an Apple Watch. Use demo data to try the screen."
        case .live, .demo: ""
        }
    }
}

#Preview {
    WristLiveView()
        .environment(WatchLink())
        .appRoot()
}
