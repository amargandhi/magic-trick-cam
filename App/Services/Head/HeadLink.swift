//  HeadLink.swift
//  The backup remote: head nods and shakes read from AirPods on the iPhone itself (no Watch needed).
//  Views read `status(at:)`, the live angles and the counts. The app points `onGesture` at the stage.
//  Untested on real AirPods: thresholds, which way pitch goes on a nod, and the delay are all unverified.

import CoreMotion
import Foundation
import Observation
import UIKit

@Observable
final class HeadLink {
    enum Status: Equatable {
        /// No headphone motion on this device (Simulator, older iPhones).
        case unsupported
        /// Motion & Fitness access is off for this app in Settings.
        case notAuthorised
        /// Waiting for AirPods with head tracking to connect and send motion.
        case noHeadphones
        /// Samples are arriving.
        case live
    }

    /// Head pitch and yaw in degrees, for a tuning readout.
    private(set) var pitchDegrees = 0.0
    private(set) var yawDegrees = 0.0
    private(set) var lastGesture: WristGesture?
    private(set) var lastGestureDate: Date?
    private(set) var nodCount = 0
    private(set) var shakeCount = 0
    /// The app still wants motion while waiting for AirPods to connect.
    private(set) var isRunning = false
    /// Called on the main actor once for each nod or shake. The app points this at the stage.
    @ObservationIgnored var onGesture: ((WristGesture) -> Void)?

    /// The delegate says AirPods with head tracking are connected (samples may not have arrived yet).
    private(set) var isConnected = false
    private var lastSampleDate: Date?
    private var detector = HeadGestureDetector()
    private let receiver = HeadReceiver()
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    private let staleAfter: TimeInterval = 2

    init() {
        receiver.onSample = { [weak self] pitch, yaw, time in self?.receive(pitch: pitch, yaw: yaw, time: time) }
        receiver.onConnection = { [weak self] connected in
            guard let self else { return }
            self.isConnected = connected
            if connected {
                if self.isRunning { self.receiver.start() }
            } else {
                self.receiver.stop()
                self.lastSampleDate = nil
                self.detector.reset()
            }
        }
        receiver.startConnectionUpdates()
    }

    func status(at now: Date = .now) -> Status {
        if !receiver.isAvailable { return .unsupported }
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .denied, .restricted: return .notAuthorised
        default: break
        }
        if let lastSampleDate, now.timeIntervalSince(lastSampleDate) < staleAfter { return .live }
        return .noHeadphones
    }

    /// Safe to call more than once. Asks for Motion & Fitness access the first time.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        detector.reset()
        haptic.prepare()
        receiver.startConnectionUpdates()
        if isConnected || receiver.isAvailable { receiver.start() }
    }

    func stop() {
        isRunning = false
        receiver.stop()
        receiver.stopConnectionUpdates()
        isConnected = false
        lastSampleDate = nil
        detector.reset()
    }

    private func receive(pitch: Double, yaw: Double, time: TimeInterval) {
        guard isRunning else { return }
        lastSampleDate = .now
        pitchDegrees = pitch * 180 / .pi
        yawDegrees = yaw * 180 / .pi
        guard let gesture = detector.process(pitch: pitch, yaw: yaw, time: time) else { return }
        lastGesture = gesture
        lastGestureDate = .now
        if gesture == .nod { nodCount += 1 } else if gesture == .shake { shakeCount += 1 }
        haptic.impactOccurred()
        onGesture?(gesture)
    }
}

/// Owns the motion manager. Samples arrive on the main queue and are handed over as plain numbers.
nonisolated final class HeadReceiver: NSObject, CMHeadphoneMotionManagerDelegate, @unchecked Sendable {
    var onSample: (@MainActor (Double, Double, TimeInterval) -> Void)?
    var onConnection: (@MainActor (Bool) -> Void)?

    private let manager = CMHeadphoneMotionManager()

    override init() {
        super.init()
        manager.delegate = self
    }

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func startConnectionUpdates() {
        guard !manager.isConnectionStatusActive else { return }
        manager.startConnectionStatusUpdates()
    }

    func stopConnectionUpdates() {
        guard manager.isConnectionStatusActive else { return }
        manager.stopConnectionStatusUpdates()
    }

    func start() {
        guard !manager.isDeviceMotionActive else { return }
        let handler = onSample
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion, self?.manager.isDeviceMotionActive == true else { return }
            let pitch = motion.attitude.pitch
            let yaw = motion.attitude.yaw
            let time = motion.timestamp
            MainActor.assumeIsolated { handler?(pitch, yaw, time) }
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) { publish(true) }
    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) { publish(false) }

    private func publish(_ connected: Bool) {
        let handler = onConnection
        Task { @MainActor [weak self] in
            guard self?.manager.isConnectionStatusActive == true else { return }
            handler?(connected)
        }
    }
}
