//  WatchHomeView.swift
//  One screen: iPhone reachability, Start recording and Stop for the iPhone's Perform screen, a large Tap button
//  (also the double-tap hand gesture), Start/Stop to arm raise and turn, live angles for tuning, and a count per gesture.

import SwiftUI

struct WatchHomeView: View {
    @Environment(SensorSession.self) private var sensors

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                reachability

                if let count = sensors.moveCountdown {
                    Text("Get ready… \(count)")
                        .font(.headline.monospacedDigit())
                } else if sensors.isRecordingMove {
                    Text("Recording your move")
                        .font(.headline)
                }

                performance

                Button {
                    sensors.tap()
                } label: {
                    Label(WristGesture.tap.title, systemImage: WristGesture.tap.symbol)
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(.borderedProminent)
                .handGestureShortcut(.primaryAction)
                .accessibilityHint("Sends a cue to the iPhone. Double-tap your fingers to press it.")

                Button {
                    Task { await sensors.toggle() }
                } label: {
                    Label(sensors.isRunning ? "Stop gestures" : "Start gestures",
                          systemImage: sensors.isRunning ? "stop.fill" : "play.fill")
                }
                .tint(sensors.isRunning ? .red : .green)
                .disabled(sensors.state == .starting)

                if case .failed(let message) = sensors.state {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                angles
                counts
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Magic Trick Cam")
    }

    @ViewBuilder
    private var reachability: some View {
        if sensors.isPhoneReachable {
            Label("iPhone connected", systemImage: "iphone.radiowaves.left.and.right")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Label("iPhone not reachable", systemImage: "iphone.slash")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
                .accessibilityHint("Open Magic Trick Cam on the iPhone. Gestures are not sent until it is reachable.")
        }
    }

    /// Start recording and Stop for the iPhone's Perform screen. Both always show, because the iPhone does not
    /// report back; a line under them says what the Watch last sent.
    private var performance: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Button {
                    sensors.requestPerformance(start: true)
                } label: {
                    Label("Start recording", systemImage: "record.circle")
                        .labelStyle(.titleAndIcon)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .tint(.red)
                .accessibilityHint("Starts recording on the iPhone's Perform screen.")

                Button {
                    sensors.requestPerformance(start: false)
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityHint("Stops recording on the iPhone.")
            }
            .disabled(!sensors.isPhoneReachable)

            if sensors.lastPerformDropped {
                Text("Not sent: iPhone not reachable")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            } else if let start = sensors.lastPerformRequest {
                Text(start ? "Start sent to iPhone" : "Stop sent to iPhone")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var angles: some View {
        HStack {
            angle("Lift", sensors.elevationDegrees)
            angle("Roll", sensors.rollDegrees)
        }
        .font(.footnote.monospacedDigit())
        .opacity(sensors.isRunning ? 1 : 0.5)
    }

    private func angle(_ name: String, _ degrees: Double) -> some View {
        Text("\(name) \(Int(degrees.rounded()))°")
            .frame(maxWidth: .infinity)
            .accessibilityLabel("\(name) \(Int(degrees.rounded())) degrees")
    }

    private var counts: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(WristGesture.triggers) { gesture in
                HStack {
                    Label(gesture.title, systemImage: gesture.symbol)
                    Spacer()
                    Text(sensors.count(of: gesture).formatted())
                        .monospacedDigit()
                }
                .fontWeight(sensors.lastGesture == gesture ? .semibold : .regular)
                .accessibilityElement(children: .combine)
            }
            if sensors.lastGestureDropped {
                Text("Last cue not sent: iPhone not reachable")
                    .foregroundStyle(.orange)
            }
        }
        .font(.footnote)
    }
}

#Preview {
    WatchHomeView()
        .environment(SensorSession())
}
