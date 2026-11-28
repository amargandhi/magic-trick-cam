//  HeadCheckView.swift
//  A small check screen for the AirPods backup remote: is it live, the live angles, and the last gesture.
//  Not wired into navigation here; the screens branch links to it.

import SwiftUI

struct HeadCheckView: View {
    let link: HeadLink

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            List {
                Section {
                    LabeledContent("Status") {
                        Label(statusText(link.status(at: context.date)), systemImage: statusSymbol(link.status(at: context.date)))
                            .foregroundStyle(Tokens.Palette.ink)
                    }
                    Text(statusDetail(link.status(at: context.date)))
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2)
                }

                Section("Head angle") {
                    LabeledContent("Up and down", value: degrees(link.pitchDegrees))
                    LabeledContent("Side to side", value: degrees(link.yawDegrees))
                }
                .font(Tokens.Typo.body)

                Section("Gestures") {
                    LabeledContent("Last gesture") {
                        if let gesture = link.lastGesture, let date = link.lastGestureDate {
                            Text("\(gesture.title), \(date.formatted(date: .omitted, time: .standard))")
                        } else {
                            Text("None yet")
                        }
                    }
                    LabeledContent("Nods", value: "\(link.nodCount)")
                    LabeledContent("Shakes", value: "\(link.shakeCount)")
                }
            }
            .monospacedDigit()
        }
        .scrollContentBackground(.hidden)
        .background(Tokens.Palette.paper)
        .navigationTitle("AirPods remote")
        .onAppear { link.start() }
    }

    private func degrees(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0))))°"
    }

    private func statusText(_ status: HeadLink.Status) -> String {
        switch status {
        case .unsupported: "Not available"
        case .notAuthorised: "No access to motion"
        case .noHeadphones: "No AirPods"
        case .live: "Live"
        }
    }

    private func statusSymbol(_ status: HeadLink.Status) -> String {
        switch status {
        case .unsupported: "xmark.circle"
        case .notAuthorised: "lock"
        case .noHeadphones: "airpods.pro"
        case .live: "checkmark.circle"
        }
    }

    private func statusDetail(_ status: HeadLink.Status) -> String {
        switch status {
        case .unsupported: "This device can't read head movement from AirPods. The Simulator never can."
        case .notAuthorised: "Turn on Motion & Fitness for Magic Trick Cam in Settings."
        case .noHeadphones: "Put in AirPods Pro, or other AirPods with head tracking."
        case .live: "Nod or shake your head to try it."
        }
    }
}

#Preview {
    NavigationStack {
        HeadCheckView(link: HeadLink())
    }
    .kitRoot()
}
