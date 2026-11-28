//  SensorSession.swift
//  Heart rate comes from HealthKit and only streams live during a workout session, so Start begins one.
//  Motion comes from Core Motion at 50 Hz. Every 0.2 s the latest values go to the iPhone.
//  Stop discards the workout, so demo runs don't fill the person's Health app.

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
    private(set) var heartRate: Double?
    private(set) var intensity: Double = 0
    private(set) var flicks = 0
    var isPhoneReachable: Bool { link.isReachable }

    private let healthStore = HKHealthStore()
    private let motion = CMMotionManager()
    private let healthDelegate = HeartRateDelegate()
    private let link = PhoneLink()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var sendTask: Task<Void, Never>?
    private var pitch = 0.0
    private var roll = 0.0
    private var pendingGesture: WristGesture?
    private var lastFlick = Date.distantPast

    /// Rotation speed (rad/s) that counts as a flick, and the quiet time after one.
    private let flickThreshold = 7.0
    private let flickCooldown = 0.6

    init() {
        healthDelegate.onHeartRate = { [weak self] bpm in self?.heartRate = bpm }
        link.activate()
    }

    var isRunning: Bool { state == .running }

    func toggle() async {
        if isRunning { await stop() } else { await start() }
    }

    func start() async {
        guard state != .running, state != .starting else { return }
        state = .starting
        do {
            guard HKHealthStore.isHealthDataAvailable() else { throw SessionError.noHealthData }
            try await healthStore.requestAuthorization(
                toShare: [HKObjectType.workoutType()],
                read: [HKQuantityType(.heartRate)]
            )
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .other
            configuration.locationType = .unknown

            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
            builder.delegate = healthDelegate
            self.session = session
            self.builder = builder

            let startDate = Date()
            session.startActivity(with: startDate)
            try await builder.beginCollection(at: startDate)

            startMotion()
            startSending()
            state = .running
        } catch {
            await tearDown()
            state = .failed(error.localizedDescription)
        }
    }

    func stop() async {
        await tearDown()
        state = .idle
    }

    private func tearDown() async {
        sendTask?.cancel()
        sendTask = nil
        motion.stopDeviceMotionUpdates()
        session?.end()
        if let builder {
            try? await builder.endCollection(at: .now)
            builder.discardWorkout()
        }
        session = nil
        builder = nil
        link.send(frame(), running: false)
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
        pitch = data.attitude.pitch
        roll = data.attitude.roll

        let r = data.rotationRate
        let spin = (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot()
        if spin > flickThreshold, Date().timeIntervalSince(lastFlick) > flickCooldown {
            lastFlick = .now
            flicks += 1
            pendingGesture = .flick
            WKInterfaceDevice.current().play(.click)
        }
    }

    // MARK: Sending

    private func startSending() {
        sendTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self else { return }
                self.link.send(self.frame(), running: true)
                self.pendingGesture = nil
            }
        }
    }

    private func frame() -> SensorFrame {
        SensorFrame(date: .now, heartRate: heartRate, intensity: intensity, pitch: pitch, roll: roll, gesture: pendingGesture)
    }

    private enum SessionError: LocalizedError {
        case noHealthData
        var errorDescription: String? { "Health data isn't available on this Watch." }
    }
}

/// HealthKit calls this on a background queue; it hands each new heart rate to the main actor.
nonisolated final class HeartRateDelegate: NSObject, HKLiveWorkoutBuilderDelegate, @unchecked Sendable {
    var onHeartRate: (@MainActor (Double) -> Void)?

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartRate = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRate),
              let quantity = workoutBuilder.statistics(for: heartRate)?.mostRecentQuantity() else { return }
        let bpm = quantity.doubleValue(for: .count().unitDivided(by: .minute()))
        let handler = onHeartRate
        Task { @MainActor in handler?(bpm) }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
