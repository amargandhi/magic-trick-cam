//  GestureDetector.swift
//  Turns motion samples into wrist gestures. Pure and deterministic, so it is unit-tested with synthetic
//  samples (Tests/GestureDetectorTests.swift) and runs unchanged on the Watch at 50 Hz.
//
//  Axes are Core Motion's device axes. Gravity points down, in g. Rotation rate is in rad/s.
//  +x points along the forearm; `handSign` makes it point towards the hand (+1) or the elbow (-1).

import Foundation

nonisolated struct GestureDetector: Sendable {
    /// Every threshold in one place, so they can be tuned on the wrist against the live readout.
    enum Tuning {
        /// Raise fires when the hand rises above this elevation (degrees above level)…
        static let raiseFireDegrees = 25.0
        /// …having first been below this one. Dropping below it again re-arms the raise.
        static let raiseArmDegrees = -10.0
        /// The hand must stay above the fire line this long (seconds) before raise fires, so a quick reach doesn't.
        static let raiseDwell = 0.08

        /// Turn fires when the forearm rolls this far (degrees) within the window.
        static let turnDegrees = 75.0
        /// The sliding window for turn, in seconds.
        static let turnWindow = 0.6
        /// Turns are ignored for this long after one fires, in seconds…
        static let turnCooldown = 0.8
        /// …and until the roll rate about the forearm has dropped below this (rad/s, about 60°/s),
        /// so the return stroke doesn't fire a second turn.
        static let turnSettledRate = 1.0
        /// The roll about x must be at least this many times the rotation about y or z in the same window.
        static let turnDominance = 1.5
        /// While elevation changes faster than this (degrees per second), the arm is lifting or dropping,
        /// so turns are suppressed…
        static let raiseMotionDegreesPerSecond = 90.0
        /// …and for this long afterwards, in seconds.
        static let raiseMotionHold = 0.3
        /// Elevation rate smoothing (0…1, higher follows faster).
        static let elevationRateSmoothing = 0.3

        /// Gaps longer than this (seconds) are treated as this long when integrating.
        static let maxStep = 0.1
    }

    /// +1 when the Watch's +x axis points towards the hand, -1 when it points towards the elbow.
    var handSign: Double

    /// Hand direction above level, in radians. Positive is hand up.
    private(set) var elevation = 0.0
    /// Roll of the forearm, in radians: 0 with the face up, positive or negative as the wrist turns.
    private(set) var roll = 0.0
    /// True once the hand has been low enough that the next raise will fire.
    private(set) var raiseArmed = false

    private var lastTime: Double?
    private var elevationRate = 0.0
    private var lastFastElevation = -Double.infinity
    private var lastTurn = -Double.infinity
    private var turnArmed = true
    private var aboveFireSince: Double?
    private var window: [(time: Double, x: Double, y: Double, z: Double)] = []

    init(handSign: Double = 1) {
        self.handSign = handSign >= 0 ? 1 : -1
    }

    /// Feed one sample; returns the gesture that fired on it, if any.
    mutating func process(
        gravityX: Double, gravityY: Double, gravityZ: Double,
        rotationX: Double, rotationY: Double, rotationZ: Double,
        time: Double
    ) -> WristGesture? {
        let step = lastTime.map { min(max(time - $0, 0), Tuning.maxStep) } ?? 0
        lastTime = time

        // Elevation and roll from gravity.
        let newElevation = asin(min(max(-gravityX * handSign, -1), 1))
        if step > 0 {
            let rate = (newElevation - elevation) / step
            elevationRate += (rate - elevationRate) * Tuning.elevationRateSmoothing
        }
        elevation = newElevation
        roll = atan2(gravityY, -gravityZ)
        if abs(degrees(elevationRate)) > Tuning.raiseMotionDegreesPerSecond { lastFastElevation = time }

        // Turn: re-arm after the quiet time once the roll has settled, then integrate the signed rate
        // about the forearm (x) over the sliding window. Rotation before re-arming never counts.
        if !turnArmed, time - lastTurn >= Tuning.turnCooldown, abs(rotationX) < Tuning.turnSettledRate {
            turnArmed = true
            window.removeAll()
        }
        window.append((time, rotationX * step, rotationY * step, rotationZ * step))
        window.removeAll { time - $0.time > Tuning.turnWindow }

        // Raise: armed below the arm line, fires after a short dwell above the fire line.
        let elevationDegrees = degrees(elevation)
        if elevationDegrees < Tuning.raiseArmDegrees { raiseArmed = true }
        if elevationDegrees > Tuning.raiseFireDegrees {
            if aboveFireSince == nil { aboveFireSince = time }
        } else {
            aboveFireSince = nil
        }
        if raiseArmed, let since = aboveFireSince, time - since >= Tuning.raiseDwell {
            raiseArmed = false
            window.removeAll()   // the lift's own rotation must not count towards a turn
            lastFastElevation = time
            return .raise
        }

        let turnAllowed = turnArmed && time - lastFastElevation >= Tuning.raiseMotionHold
        if turnAllowed {
            let x = abs(window.reduce(0) { $0 + $1.x })   // signed sum: 75° either way
            let y = abs(window.reduce(0) { $0 + $1.y })
            let z = abs(window.reduce(0) { $0 + $1.z })
            if degrees(x) > Tuning.turnDegrees, x >= Tuning.turnDominance * max(y, z) {
                lastTurn = time
                turnArmed = false
                window.removeAll()
                return .turn
            }
        }
        return nil
    }

    /// Clears everything except `handSign`, for a fresh start.
    mutating func reset() {
        self = GestureDetector(handSign: handSign)
    }

    private func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
}
