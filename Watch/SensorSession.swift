//  SensorSession.swift
//  Start begins a workout session, which keeps the app running with the wrist down. Nothing is read from
//  or saved to Health. Core Motion runs at 50 Hz into GestureDetector; each gesture is sent to the iPhone
//  the moment it fires, with its own haptic. Every 0.2 s a frame goes too, for the status readout.

import CoreMotion
import Foundation
import HealthKit
import Observation
import WatchKit

@Observable
final class SensorSession {
    enum State: Equatable {
        case idle, starting, running
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var intensity: Double = 0
    /// Live angles for tuning, in degrees.
    private(set) var elevationDegrees: Double = 0
    private(set) var rollDegrees: Double = 0
    private(set) var counts: [WristGesture: Int] = [:]
    private(set) var lastGesture: WristGesture?
    /// True when the last gesture was dropped because the iPhone wasn't reachable.
    private(set) var lastGestureDropped = false
    private(set) var isPhoneReachable = false
    private(set) var connectNote: String = ""
    private(set) var isRecordingMove = false
    /// What the Watch last sent: true = start recording, false = stop, nil = nothing yet.
    private(set) var lastPerformRequest: Bool?
    private(set) var lastPerformDropped = false
    private(set) var moveCountdown: Int?
    private(set) var moveProgress = 0.0
    private(set) var moveResult: MoveStatus?
    private(set) var wristMoveTakes = 0

    private let healthStore = HKHealthStore()
    private let motion = CMMotionManager()
    private let link = PhoneLink()
    private var session: HKWorkoutSession?
    private var sendTask: Task<Void, Never>?
    private var detector = GestureDetector()
    @ObservationIgnored private var moveMatcher = MoveMatcher(takes: MoveTakeStore.load(key: MoveTakeStore.wristKey))
    @ObservationIgnored private var moveTask: Task<Void, Never>?
    @ObservationIgnored private var moveSamples: [(time: Double, rate: [Double])] = []
    @ObservationIgnored private var moveIsExtra = false
    /// Identifies this app run; with `sequence` it lets the iPhone ignore a gesture it has already handled.
    private let source = UUID()
    private var sequence = 0

    init() {
        wristMoveTakes = moveMatcher.takes.count
        link.onReachabilityChange = { [weak self] reachable in
            guard let self else { return }
            self.isPhoneReachable = reachable
            if reachable, !self.isRunning { self.link.send(self.frame(armed: false), running: false) }
        }
        link.onCommand = { [weak self] command in self?.handle(command) }
        link.activate()
    }

    var isRunning: Bool { state == .running }

    func count(of gesture: WristGesture) -> Int { counts[gesture, default: 0] }

    func connectToPhone() {
        link.reconnect { [weak self] note in
            guard let self else { return }
            self.connectNote = note + "\n" + self.link.diagnostics
            self.isPhoneReachable = self.link.isReachable
        }

        Task { @MainActor [weak self] in
            let clock = ContinuousClock()
            let start = clock.now
            for seconds in [1, 3] {
                try? await clock.sleep(until: start + .seconds(seconds))
                guard let self, !Task.isCancelled else { return }
                self.isPhoneReachable = self.link.isReachable
                if let separator = self.connectNote.lastIndex(of: "\n") {
                    self.connectNote = String(self.connectNote[...separator]) + self.link.diagnostics
                }
            }
        }
    }

    func toggle() async {
        if isRunning { await stop() } else { await start() }
    }

    func start() async {
        guard state != .running, state != .starting else { return }
        state = .starting
        do {
            guard HKHealthStore.isHealthDataAvailable() else { throw SessionError.noHealthData }
            // A workout session needs permission to share workouts; nothing is read, and the workout is never saved.
            try await healthStore.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [])
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .other
            configuration.locationType = .unknown

            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            self.session = session
            session.startActivity(with: .now)

            detector = GestureDetector(handSign: Self.handSign())
            moveMatcher.reset()
            startMotion()
            startSending()
            moveResult = nil
            state = .running
        } catch {
            tearDown()
            state = .failed("Raise and turn are off: \(error.localizedDescription) Tap still works while this screen is open.")
        }
    }

    func stop() async {
        tearDown()
        state = .idle
    }

    /// The on-screen button and the double-tap hand gesture. Works without the workout session, while the app is open.
    func tap() {
        fire(.tap)
    }

    /// Start recording or Stop on the iPhone's Perform screen, so the phone can face away on the back camera.
    /// The iPhone does not report back, so the Watch shows only what it sent.
    func requestPerformance(start: Bool) {
        let sent = link.sendPerform(start: start)
        isPhoneReachable = link.isReachable
        lastPerformDropped = !sent
        if sent { lastPerformRequest = start }
        WKInterfaceDevice.current().play(sent ? (start ? .start : .stop) : .failure)
    }

    private func tearDown() {
        sendTask?.cancel()
        sendTask = nil
        if !isRecordingMove { motion.stopDeviceMotionUpdates() }
        moveMatcher.reset()
        session?.end()
        session = nil
        link.send(frame(armed: false), running: false)
    }

    /// +1 when the Watch's +x axis points towards the hand: left wrist with crown right, or right wrist with crown left.
    private static func handSign() -> Double {
        let device = WKInterfaceDevice.current()
        let standard = (device.wristLocation == .left && device.crownOrientation == .right)
            || (device.wristLocation == .right && device.crownOrientation == .left)
        return standard ? 1 : -1
    }

    // MARK: Motion

    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 50
        // The main queue, so the handler runs on the main actor like the rest of this class.
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            MainActor.assumeIsolated { self?.ingest(data) }
        }
    }

    private func ingest(_ data: CMDeviceMotion) {
        guard isRunning || isRecordingMove else { return }
        let a = data.userAcceleration
        let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        intensity = intensity * 0.85 + magnitude * 0.15

        let g = data.gravity
        let r = data.rotationRate
        if isRunning {
            let gesture = detector.process(
                gravityX: g.x, gravityY: g.y, gravityZ: g.z,
                rotationX: r.x, rotationY: r.y, rotationZ: r.z,
                time: data.timestamp
            )
            elevationDegrees = detector.elevation * 180 / .pi
            rollDegrees = detector.roll * 180 / .pi
            if let gesture { fire(gesture) }
        }

        if isRecordingMove {
            moveSamples.append((data.timestamp, [r.x, r.y, r.z]))
            if let first = moveSamples.first {
                moveProgress = min(1, (data.timestamp - first.time) / MoveMatcher.Tuning.takeDuration)
                if moveProgress >= 1 { finishMoveCapture() }
            }
        } else if moveMatcher.process(x: r.x, y: r.y, z: r.z, time: data.timestamp) {
            fire(.wristMove)
        }
    }

    private func fire(_ gesture: WristGesture) {
        sequence += 1
        let sent = link.send(GestureEvent(source: source, sequence: sequence, gesture: gesture, date: .now))
        isPhoneReachable = link.isReachable
        counts[gesture, default: 0] += 1
        lastGesture = gesture
        lastGestureDropped = !sent
        WKInterfaceDevice.current().play(Self.haptic(for: gesture))
    }

    private static func haptic(for gesture: WristGesture) -> WKHapticType {
        switch gesture {
        case .raise: .directionUp
        case .turn: .directionDown
        case .tap, .nod, .shake, .headMove: .click   // head gestures never come from the Watch
        case .flick: .retry
        case .wristMove: .notification
        }
    }

    // MARK: Move recording

    func recordMyMove() {
        guard moveTask == nil else { return }
        guard isRunning else {
            moveResult = .failed("Press Start first")
            WKInterfaceDevice.current().play(.failure)
            return
        }
        recordMove(isExtra: false)
    }

    private func handle(_ command: MoveCommand) {
        switch command {
        case .record, .recordAnother:
            discardMoveCapture()
            recordMove(isExtra: command == .recordAnother)
        case .save:
            // Older phones may still ask to save. A completed take is already stored.
            if moveTask == nil, wristMoveTakes > 0 { link.send(.saved(takes: wristMoveTakes)) }
        case .redo:
            discardMoveCapture()
        case .clear:
            discardMoveCapture()
            moveResult = nil
            saveMove([])
        }
    }

    private func recordMove(isExtra: Bool) {
        moveResult = nil
        moveTask = Task { [weak self] in
            for count in (1...3).reversed() {
                guard let self, !Task.isCancelled else { return }
                self.moveCountdown = count
                self.link.send(.countdown(count))
                WKInterfaceDevice.current().play(.click)
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled, self?.beginMoveCapture(isExtra: isExtra) == true else { return }
            try? await Task.sleep(for: .seconds(MoveMatcher.Tuning.takeDuration + 0.5))
            guard !Task.isCancelled, let self else { return }
            self.discardMoveCapture()
            self.reportMove(.failed("No motion from the Watch. Keep the Watch app open and try again."), haptic: .failure)
        }
    }

    private func beginMoveCapture(isExtra: Bool) -> Bool {
        moveCountdown = nil
        guard motion.isDeviceMotionAvailable else {
            discardMoveCapture()
            reportMove(.failed("Motion is unavailable on this Watch."), haptic: .failure)
            return false
        }
        moveIsExtra = isExtra
        moveMatcher.reset()
        WKInterfaceDevice.current().play(.start)
        isRecordingMove = true
        link.send(.recording)
        startMotion()
        return true
    }

    private func finishMoveCapture() {
        let take = MoveMatcher.resample(moveSamples)
        let isExtra = moveIsExtra
        discardMoveCapture()
        if MoveMatcher.isTooStill(take) {
            reportMove(.tooStill, haptic: .failure)
        } else {
            saveMove(isExtra ? moveMatcher.takes + [take] : [take])
            moveResult = .saved(takes: wristMoveTakes)
            WKInterfaceDevice.current().play(.success)
        }
    }

    private func reportMove(_ result: MoveStatus, haptic: WKHapticType) {
        moveResult = result
        WKInterfaceDevice.current().play(haptic)
        link.send(result)
    }

    private func discardMoveCapture() {
        moveTask?.cancel()
        moveTask = nil
        moveCountdown = nil
        moveProgress = 0
        if isRecordingMove, !isRunning { motion.stopDeviceMotionUpdates() }
        isRecordingMove = false
        moveSamples.removeAll(keepingCapacity: true)
    }

    private func saveMove(_ takes: [MoveMatcher.Take]) {
        moveMatcher = MoveMatcher(takes: takes)
        MoveTakeStore.save(moveMatcher.takes, key: MoveTakeStore.wristKey)
        wristMoveTakes = moveMatcher.takes.count
        link.send(.saved(takes: wristMoveTakes))
        link.send(frame(armed: isRunning), running: isRunning)
    }

    // MARK: Sending

    private func startSending() {
        sendTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, !Task.isCancelled else { return }
                self.link.send(self.frame(armed: true), running: true)
                self.isPhoneReachable = self.link.isReachable
            }
        }
    }

    private func frame(armed: Bool) -> SensorFrame {
        SensorFrame(date: .now, intensity: intensity, elevation: detector.elevation, roll: detector.roll,
                    isArmed: armed, wristMoveTakes: wristMoveTakes)
    }

    private enum SessionError: LocalizedError {
        case noHealthData
        var errorDescription: String? { "Workout sessions aren't available on this Watch." }
    }
}
