//  WatchLink.swift
//  The iPhone end of the Watch stream. Gestures arrive at once in their own messages and go to `onGesture`.
//  Views read `latest`, `lastGesture`, `gestureCounts` and `status(at:)`.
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
    /// The most recent gesture, live or (when `isDemo`) sample.
    private(set) var lastGesture: GestureEvent?
    /// Gestures received since launch (or since demo data was switched on or off).
    private(set) var gestureCounts: [WristGesture: Int] = [:]
    private(set) var isPaired = false
    private(set) var isAppInstalled = false
    private(set) var isDemo = false
    private(set) var isReachable = false
    private(set) var wristMoveTakes = 0
    /// Called on the main actor once for each gesture the Watch sends (never for demo data). The app points this at the stage.
    /// Counts of "start the performance" and "stop" presses on the Watch. The Perform screen watches these,
    /// so a performance on the back camera can be started from the stage, with the screen facing away.
    private(set) var performStartRequests = 0
    private(set) var performStopRequests = 0
    @ObservationIgnored var onGesture: ((WristGesture) -> Void)?
    @ObservationIgnored var onMoveStatus: ((MoveStatus) -> Void)?

    private let receiver = WatchReceiver()
    private var demoTask: Task<Void, Never>?
    @ObservationIgnored private var lastMoveCommand: UUID?
    /// The highest gesture sequence handled from each Watch app run.
    private var handledSequence: [UUID: Int] = [:]
    private let historyLimit = 150   // 30 s at 5 frames a second
    private let staleAfter: TimeInterval = 3
    /// A gesture older than this on arrival is dropped: a late cue is worse than a missed one.
    private let maxGestureAge: TimeInterval = 2

    init() {
        receiver.onFrame = { [weak self] frame in self?.receive(frame, fromDemo: false) }
        receiver.onGesture = { [weak self] event in self?.receive(event, fromDemo: false) }
        receiver.onMoveStatus = { [weak self] status in
            if case .saved(let takes) = status { self?.wristMoveTakes = takes }
            self?.onMoveStatus?(status)
        }
        receiver.onPerform = { [weak self] start in
            if start { self?.performStartRequests += 1 } else { self?.performStopRequests += 1 }
        }
        receiver.onReachabilityChange = { [weak self] reachable in self?.isReachable = reachable }
        receiver.onPairing = { [weak self] paired, installed in
            self?.isPaired = paired
            self?.isAppInstalled = installed
            if !paired || !installed { self?.wristMoveTakes = 0 }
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
        // Reachable means the Watch app is open and talking to the phone, so it is connected even
        // before gestures are armed (and the pairing flags can lag behind after a re-pair).
        if isReachable { return .live }
        if !isPaired { return .notPaired }
        if !isAppInstalled { return .appNotInstalled }
        if let latest, latest.isArmed, now.timeIntervalSince(latest.date) < staleAfter { return .live }
        return .waiting
    }

    func count(of gesture: WristGesture) -> Int { gestureCounts[gesture, default: 0] }

    @discardableResult
    func send(_ command: MoveCommand) -> Bool {
        guard receiver.isSupported else { return false }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return false }
        let request = UUID()
        lastMoveCommand = request
        session.sendMessage(MoveMessage.encode(command), replyHandler: nil) { @Sendable [weak self] _ in
            Task { @MainActor in
                guard let self, self.lastMoveCommand == request else { return }
                self.onMoveStatus?(.failed("The Watch didn't answer. Open the Watch app."))
            }
        }
        return true
    }

    func setDemo(_ on: Bool) {
        guard on != isDemo else { return }
        isDemo = on
        history.removeAll()
        latest = nil
        lastGesture = nil
        gestureCounts = [:]
        demoTask?.cancel()
        demoTask = on ? Task { [weak self] in await self?.runDemo() } : nil
    }

    private func receive(_ frame: SensorFrame, fromDemo: Bool) {
        if !fromDemo, let takes = frame.wristMoveTakes { wristMoveTakes = takes }
        guard fromDemo == isDemo else { return }   // real frames don't mix into a demo run
        latest = frame
        history.append(frame)
        if history.count > historyLimit { history.removeFirst(history.count - historyLimit) }
    }

    private func receive(_ event: GestureEvent, fromDemo: Bool) {
        guard fromDemo == isDemo else { return }
        // Never deliver the same gesture twice, nor one older than a gesture already handled.
        if let handled = handledSequence[event.source], event.sequence <= handled { return }
        handledSequence[event.source] = event.sequence
        if !fromDemo, Date.now.timeIntervalSince(event.date) > maxGestureAge { return }
        lastGesture = event
        gestureCounts[event.gesture, default: 0] += 1
        if !fromDemo { onGesture?(event.gesture) }
    }

    /// Sample angles that sway, and a sample raise or turn every few seconds. Never reaches `onGesture`.
    private func runDemo() async {
        var tick = 0
        let source = UUID()
        while !Task.isCancelled {
            tick += 1
            let frame = SensorFrame(
                date: .now,
                intensity: Double.random(in: 0.01...0.05),
                elevation: sin(Double(tick) / 20) * 0.6,
                roll: cos(Double(tick) / 27) * 0.4
            )
            receive(frame, fromDemo: true)
            if tick % 35 == 0 {
                receive(GestureEvent(source: source, sequence: tick, gesture: tick % 70 == 0 ? .turn : .raise, date: .now), fromDemo: true)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}

/// WatchConnectivity calls back on a background queue; this decodes there and hands values to the main actor.
nonisolated final class WatchReceiver: NSObject, WCSessionDelegate, @unchecked Sendable {
    var onFrame: (@MainActor (SensorFrame) -> Void)?
    var onGesture: (@MainActor (GestureEvent) -> Void)?
    var onMoveStatus: (@MainActor (MoveStatus) -> Void)?
    var onPerform: (@MainActor (Bool) -> Void)?
    var onReachabilityChange: (@MainActor (Bool) -> Void)?
    var onPairing: (@MainActor (Bool, Bool) -> Void)?

    var isSupported: Bool { WCSession.isSupported() }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func deliver(_ message: [String: Any]) {
        if let command = message[WatchMessage.performKey] as? String {
            let handler = onPerform
            let start = command == WatchMessage.performStart
            Task { @MainActor in handler?(start) }
            return
        }
        if let status = MoveMessage.decodeStatus(message) {
            let handler = onMoveStatus
            Task { @MainActor in handler?(status) }
            return
        }
        if let event = WatchMessage.decodeGesture(message) {
            let handler = onGesture
            Task { @MainActor in handler?(event) }
            return
        }
        deliverFrame(message)
    }

    private func deliverFrame(_ message: [String: Any]) {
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

    private func publishReachability(_ session: WCSession) {
        let reachable = session.activationState == .activated && session.isReachable
        let handler = onReachabilityChange
        Task { @MainActor in handler?(reachable) }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        publishPairing(session)
        publishReachability(session)
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        publishPairing(session)
        publishReachability(session)
    }
    func sessionReachabilityDidChange(_ session: WCSession) { publishReachability(session) }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { deliver(message) }
    // Application context only ever holds a frame (gestures are never queued), so no gesture can arrive late this way.
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard WatchMessage.decodeGesture(applicationContext) == nil else { return }
        deliverFrame(applicationContext)
    }
    func sessionDidBecomeInactive(_ session: WCSession) { publishReachability(session) }
    func sessionDidDeactivate(_ session: WCSession) {
        publishReachability(session)
        session.activate()   // after switching Watches
    }
}
