//  WatchLink.swift
//  The iPhone end of the Watch stream. Views read `latest`, `history` and `status(at:)`.
//  Demo data is an honest stand-in for the simulator or a missing Watch, and the screen always says when it's on.

import Foundation
import Observation
import WatchConnectivity

@Observable
final class WatchLink {
    enum Status: Equatable {
        /// No WatchConnectivity (iPad, some simulators).
        case unsupported
        case notPaired
        case appNotInstalled
        /// Paired and installed, but no frame in the last few seconds: open the Watch app and tap Start.
        case waiting
        case live
        case demo
    }

    private(set) var latest: SensorFrame?
    /// The last 30 seconds, oldest first.
    private(set) var history: [SensorFrame] = []
    private(set) var flickCount = 0
    private(set) var isPaired = false
    private(set) var isAppInstalled = false
    private(set) var isDemo = false
    /// Called once for each gesture the Watch reports (never for demo data). The app points this at the stage.
    @ObservationIgnored var onGesture: ((WristGesture) -> Void)?

    private let receiver = WatchReceiver()
    private var demoTask: Task<Void, Never>?
    private let historyLimit = 150   // 30 s at 5 frames a second
    private let staleAfter: TimeInterval = 3

    init() {
        receiver.onFrame = { [weak self] frame in self?.receive(frame, fromDemo: false) }
        receiver.onPairing = { [weak self] paired, installed in
            self?.isPaired = paired
            self?.isAppInstalled = installed
        }
        receiver.activate()
        #if DEBUG
        // `-wristDemo` starts with demo data, for screenshots: ./scripts/check.sh wrist -wristDemo
        if ProcessInfo.processInfo.arguments.contains("-wristDemo") { setDemo(true) }
        #endif
    }

    func status(at now: Date = .now) -> Status {
        if isDemo { return .demo }
        if !receiver.isSupported { return .unsupported }
        if !isPaired { return .notPaired }
        if !isAppInstalled { return .appNotInstalled }
        if let latest, now.timeIntervalSince(latest.date) < staleAfter { return .live }
        return .waiting
    }

    var heartRates: [Double] { history.compactMap(\.heartRate) }
    var intensities: [Double] { history.map(\.intensity) }

    func setDemo(_ on: Bool) {
        guard on != isDemo else { return }
        isDemo = on
        history.removeAll()
        latest = nil
        demoTask?.cancel()
        demoTask = on ? Task { [weak self] in await self?.runDemo() } : nil
    }

    private func receive(_ frame: SensorFrame, fromDemo: Bool) {
        guard fromDemo == isDemo else { return }   // real frames don't mix into a demo run
        latest = frame
        history.append(frame)
        if history.count > historyLimit { history.removeFirst(history.count - historyLimit) }
        if frame.gesture == .flick { flickCount += 1 }
        if let gesture = frame.gesture, !fromDemo { onGesture?(gesture) }
    }

    /// A resting heart rate that drifts and climbs with bursts of movement, and a flick every few seconds.
    private func runDemo() async {
        var bpm = 72.0
        var tick = 0
        while !Task.isCancelled {
            tick += 1
            let burst = (tick / 25) % 3 == 1                     // 5 s of movement every 15 s
            let intensity = burst ? Double.random(in: 0.25...0.6) : Double.random(in: 0.01...0.05)
            bpm += (burst ? 0.5 : -0.25) + Double.random(in: -0.4...0.4)
            bpm = min(max(bpm, 64), 128)
            let frame = SensorFrame(
                date: .now,
                heartRate: tick > 5 ? bpm : nil,                 // like the real Watch, the first reading takes a moment
                intensity: intensity,
                pitch: sin(Double(tick) / 20) * 0.6,
                roll: cos(Double(tick) / 27) * 0.4,
                gesture: tick % 35 == 0 ? .flick : nil
            )
            receive(frame, fromDemo: true)
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}

/// WatchConnectivity calls back on a background queue; this decodes there and hands values to the main actor.
nonisolated final class WatchReceiver: NSObject, WCSessionDelegate, @unchecked Sendable {
    var onFrame: (@MainActor (SensorFrame) -> Void)?
    var onPairing: (@MainActor (Bool, Bool) -> Void)?

    var isSupported: Bool { WCSession.isSupported() }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func deliver(_ message: [String: Any]) {
        guard let frame = WatchMessage.decodeFrame(message) else { return }
        let handler = onFrame
        Task { @MainActor in handler?(frame) }
    }

    private func publishPairing(_ session: WCSession) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        let handler = onPairing
        Task { @MainActor in handler?(paired, installed) }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        publishPairing(session)
    }

    func sessionWatchStateDidChange(_ session: WCSession) { publishPairing(session) }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { deliver(message) }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) { deliver(applicationContext) }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }   // after switching Watches
}
