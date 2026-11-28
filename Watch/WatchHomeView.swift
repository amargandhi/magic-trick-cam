import SwiftUI

struct WatchHomeView: View {
    @Environment(SensorSession.self) private var sensors

    private let violet = Color(red: 0.46, green: 0.28, blue: 0.80)

    var body: some View {
        TabView {
            ScrollView {
                remote
            }
            ScrollView {
                record
            }
            ScrollView {
                tuning
            }
        }
        .tabViewStyle(.verticalPage)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            moveCaptureStatus
        }
    }

    private var remote: some View {
        VStack {
            Label(remoteStatus, systemImage: "circle.fill")
                .imageScale(.small)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityHint(sensors.isPhoneReachable ? "" :
                    "Open Magic Trick Cam on the iPhone. Gestures are not sent until it is reachable.")

            if !sensors.isPhoneReachable {
                Button("Connect to iPhone", systemImage: "iphone.radiowaves.left.and.right") {
                    sensors.connectToPhone()
                }
                .buttonStyle(.borderedProminent)
            }

            if !sensors.connectNote.isEmpty {
                Text(sensors.connectNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if sensors.isRunning {
                tapButton
                    .buttonStyle(.borderedProminent)
                    .tint(violet)
                armingButton
                    .buttonStyle(.bordered)
            } else {
                armingButton
                    .buttonStyle(.borderedProminent)
                    .tint(violet)
                tapButton
                    .buttonStyle(.bordered)
            }

            if case .failed(let message) = sensors.state {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var remoteStatus: String {
        if !sensors.isPhoneReachable { return "iPhone not reachable" }
        if sensors.state == .starting { return "Arming gestures…" }
        return sensors.isRunning ? "iPhone connected" : "Tap Start to arm gestures"
    }

    private var tapButton: some View {
        Button {
            sensors.tap()
        } label: {
            Label("Tap", systemImage: WristGesture.tap.symbol)
                .font(sensors.isRunning ? .headline : .body)
                .frame(maxWidth: .infinity, minHeight: sensors.isRunning ? 56 : 44)
        }
        .handGestureShortcut(.primaryAction)
        .accessibilityHint("Sends a cue to the iPhone. Double-tap your fingers to press it.")
    }

    private var armingButton: some View {
        Button {
            Task { await sensors.toggle() }
        } label: {
            Label(sensors.isRunning ? "Stop" : "Start",
                  systemImage: sensors.isRunning ? "stop.fill" : "play.fill")
                .font(sensors.isRunning ? .body : .headline)
                .frame(maxWidth: .infinity, minHeight: sensors.isRunning ? 44 : 56)
        }
        .accessibilityLabel(sensors.isRunning ? "Stop gestures" : "Start gestures")
        .disabled(sensors.state == .starting)
    }

    private var record: some View {
        VStack {
            Button {
                sensors.recordMyMove()
            } label: {
                Text(sensors.moveResult == .tooStill ? "Record again" : "Record my move")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(sensors.moveCountdown != nil || sensors.isRecordingMove)

            Text(recordStatus)
                .font(.footnote)
                .foregroundStyle(.secondary)

            VStack {
                Button {
                    sensors.requestPerformance(start: true)
                } label: {
                    Label("Start recording", systemImage: "record.circle")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .accessibilityHint("Starts recording on the iPhone's Perform screen.")

                Button {
                    sensors.requestPerformance(start: false)
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Stops recording on the iPhone.")
            }
            .disabled(!sensors.isPhoneReachable)
        }
        .padding(.horizontal)
    }

    private var recordStatus: String {
        if sensors.lastPerformDropped { return "Not sent: iPhone not reachable" }
        if let start = sensors.lastPerformRequest {
            return start ? "Start sent to iPhone" : "Stop sent to iPhone"
        }
        return sensors.isPhoneReachable ? "iPhone connected" : "iPhone not reachable"
    }

    private var moveCaptureStatus: some View {
        Group {
            if let count = sensors.moveCountdown {
                Text("\(count)")
                    .font(.largeTitle)
                    .monospacedDigit()
                    .accessibilityLabel("Get ready, \(count)")
            } else if sensors.isRecordingMove {
                VStack {
                    Text("Go")
                        .font(.largeTitle)
                    ProgressView(value: sensors.moveProgress)
                        .progressViewStyle(.linear)
                        .accessibilityLabel("Recording progress")
                }
            } else {
                switch sensors.moveResult {
                case .saved: Text("Saved")
                case .tooStill: Text("Move more")
                case .failed(let reason): Text(reason)
                default: EmptyView()
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.horizontal)
    }

    private var tuning: some View {
        VStack(alignment: .leading) {
            Text("Tuning")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading) {
                angle("Lift", sensors.elevationDegrees)
                angle("Roll", sensors.rollDegrees)
                Text("Move takes: \(sensors.wristMoveTakes)")
                    .monospacedDigit()
            }

            Divider()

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
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    private func angle(_ name: String, _ degrees: Double) -> some View {
        let rounded = Int(degrees.rounded())
        return Text("\(name) \(rounded)°")
            .monospacedDigit()
            .accessibilityLabel("\(name) \(rounded) degrees")
    }
}

#Preview {
    WatchHomeView()
        .environment(SensorSession())
}
