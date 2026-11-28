//  AirPodsStatusChip.swift
//  Plain words for the backup remote: AirPods that report head movement (nod and shake).

import SwiftUI

struct AirPodsStatusChip: View {
    @Environment(HeadLink.self) private var head

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let status = head.status(at: context.date)
            Label(Self.text(status), systemImage: Self.symbol(status))
                .font(Tokens.Typo.caption)
                .foregroundStyle(.primary)
                .padding(.horizontal, Tokens.Space.sm)
                .frame(minHeight: Tokens.Space.touch)
                .glassEffect()
                .accessibilityElement(children: .combine)
                .accessibilityLabel("AirPods: \(Self.text(status))")
        }
    }

    static func text(_ status: HeadLink.Status) -> String {
        switch status {
        case .live: "AirPods connected"
        case .noHeadphones: "No AirPods"
        case .notAuthorised: "Motion access is off"
        case .unsupported: "No AirPods on this device"
        }
    }

    static func symbol(_ status: HeadLink.Status) -> String {
        switch status {
        case .live: "airpods.pro"
        case .noHeadphones, .notAuthorised, .unsupported: "airpods"
        }
    }
}
