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

    private let healthStore = HKHealthStore()
    private let motion = CMMotionManager()
    private let link = PhoneLink()
    private var session: HKWorkoutSession?
    private var sendTask: Task<Void, Never>?
    private var detector = GestureDetector()
    /// Identifies this app run; with `sequence` it lets the iPhone ignore a gesture it has already handled.
    private let source = UUID()
    private var sequence = 0

    init() {
        link.onReachabilityChange = { [weak self] reachable in self?.isPhoneReachable = reachable }
        link.activate()
    }

    var isRunning: Bool { state == .running }

    func count(of gesture: WristGesture) -> Int { counts[gesture, default: 0] }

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
            startMotion()
            startSending()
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

    private func tearDown() {
        sendTask?.cancel()
        sendTask = nil
        motion.stopDeviceMotionUpdates()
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
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 50
        // The main queue, so the handler runs on the main actor like the rest of this class.
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            MainActor.assumeIsolated { self?.ingest(data) }
        }
    }

    private func ingest(_ data: CMDeviceMotion) {
        let a = data.userAcceleration
        let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        intensity = intensity * 0.85 + magnitude * 0.15

        let g = data.gravity
        let r = data.rotationRate
        let gesture = detector.process(
            gravityX: g.x, gravityY: g.y, gravityZ: g.z,
            rotationX: r.x, rotationY: r.y, rotationZ: r.z,
            time: data.timestamp
        )
        elevationDegrees = detector.elevation * 180 / .pi
        rollDegrees = detector.roll * 180 / .pi
        if let gesture { fire(gesture) }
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
        case .tap, .nod, .shake: .click   // head gestures never come from the Watch
        case .flick: .retry
        }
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
        SensorFrame(date: .now, intensity: intensity, elevation: detector.elevation, roll: detector.roll, isArmed: armed)
    }

    private enum SessionError: LocalizedError {
        case noHealthData
        var errorDescription: String? { "Workout sessions aren't available on this Watch." }
    }
}
