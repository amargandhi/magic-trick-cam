//  StageMotionBridge.swift
//  Measures how far the phone turns about the vertical axis while ARKit changes sessions, which ARKit
//  itself cannot report. Core Motion runs independently of the AR session.
//
//  The turn is integrated from the gyroscope's rate about the gravity axis, not read from the attitude's
//  yaw angle: a phone held upright sits near the point where yaw, pitch and roll stop being separable, and
//  the yaw angle becomes unreliable exactly when we need it.

import Foundation
import os
#if !targetEnvironment(simulator)
import CoreMotion
#endif

nonisolated final class StageMotionBridge: @unchecked Sendable {
    private struct State {
        var turn = 0.0
        var lastTimestamp: TimeInterval?
        var hasSample = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    #if !targetEnvironment(simulator)
    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()
    #endif

    /// Safe to call more than once.
    func start() {
        #if !targetEnvironment(simulator)
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        let state = state
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { motion, _ in
            guard let motion else { return }
            let gravity = motion.gravity          // points down, in the phone's own axes
            let rate = motion.rotationRate        // rad/s, right-hand rule, in the phone's own axes
            let length = (gravity.x * gravity.x + gravity.y * gravity.y + gravity.z * gravity.z).squareRoot()
            guard length > 0.5 else { return }
            // Rate about "up" is the rate about minus gravity: positive is anticlockwise seen from above,
            // the same sense as a rotation about ARKit's +Y.
            let aboutUp = -(rate.x * gravity.x + rate.y * gravity.y + rate.z * gravity.z) / length
            state.withLock { state in
                if let last = state.lastTimestamp {
                    let step = motion.timestamp - last
                    if step > 0, step < 0.2 { state.turn += aboutUp * step }
                }
                state.lastTimestamp = motion.timestamp
                state.hasSample = true
            }
        }
        #endif
    }

    func stop() {
        #if !targetEnvironment(simulator)
        manager.stopDeviceMotionUpdates()
        #endif
        state.withLock { $0.lastTimestamp = nil }
    }

    /// The total turn about the vertical axis since `start()`, in radians, or nil before the first sample
    /// (and always in the Simulator). Only differences between two readings mean anything.
    func yaw() -> Double? {
        state.withLock { $0.hasSample ? $0.turn : nil }
    }
}
