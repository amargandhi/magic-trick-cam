//  WatchHomeView.swift
//  One screen: live heart rate, a motion meter, and Start/Stop.

import SwiftUI

struct WatchHomeView: View {
    @Environment(SensorSession.self) private var sensors

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                        .symbolEffect(.pulse, isActive: sensors.isRunning)
                        .accessibilityHidden(true)
                    Text(heartRateText)
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                    Text("bpm")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Heart rate \(heartRateText) beats per minute")

                Gauge(value: min(sensors.intensity, 1)) {
                    Text("Motion")
                }
                .gaugeStyle(.accessoryLinear)
                .tint(.mint)

                Text("Flicks: \(sensors.flicks)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)

                Button {
                    Task { await sensors.toggle() }
                } label: {
                    Label(sensors.isRunning ? "Stop" : "Start",
                          systemImage: sensors.isRunning ? "stop.fill" : "play.fill")
                }
                .tint(sensors.isRunning ? .red : .green)
                .disabled(sensors.state == .starting)

                if case .failed(let message) = sensors.state {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Magic Trick Cam")
    }

    private var heartRateText: String {
        sensors.heartRate.map { String(Int($0.rounded())) } ?? "--"
    }
}

#Preview {
    WatchHomeView()
        .environment(SensorSession())
}
