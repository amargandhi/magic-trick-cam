//  HeadGestureDetector.swift
//  Turns head pitch and yaw (radians, from AirPods) into a nod or a shake. Pure and testable: no Core Motion here.
//  The thresholds, the axis signs and the delay have not been tried on real AirPods yet. A dip of pitch in
//  either direction counts as a nod, so a wrong guess about which way pitch goes cannot break it.

import Foundation

nonisolated struct HeadGestureDetector: Sendable {
    /// Every threshold in one place. Angles in degrees, times in seconds.
    enum Tuning {
        /// Nod: pitch moves at least this far from where it started...
        static let nodDip = 12.0
        /// ...and comes back at least this fraction of the way...
        static let nodReturnFraction = 2.0 / 3.0
        /// ...within this long...
        static let nodWindow = 0.8
        /// ...while yaw moves less than this.
        static let nodMaxYaw = 10.0

        /// Shake: yaw swings at least this far one way, then back past where it started...
        static let shakeSwing = 15.0
        /// ...within this long...
        static let shakeWindow = 1.0
        /// ...while pitch moves less than this.
        static let shakeMaxPitch = 10.0

        /// Nothing fires for this long after a gesture.
        static let quiet = 1.0
        /// How slowly the resting angle follows the head (time constant of the average).
        static let restTimeConstant = 1.0
        /// A nod must start from a settled head: within this of the resting pitch. Stops a slow look down firing.
        static let settledPitch = 4.0
        /// A gap in samples longer than this starts afresh.
        static let maxGap = 0.5
    }

    private struct Sample {
        var time: TimeInterval
        var pitch: Double   // degrees
        var yaw: Double     // degrees, unwrapped (can run past ±180)
        var restPitch: Double
    }

    private var samples: [Sample] = []
    private var lastRawYaw: Double?
    private var unwrappedYaw = 0.0
    private var restPitch = 0.0
    private var restYaw = 0.0
    private var quietUntil: TimeInterval = -.infinity

    /// The slow average of pitch and yaw, in degrees: where the head usually points.
    var restingPitchDegrees: Double { restPitch }
    var restingYawDegrees: Double { restYaw }

    init() {}

    mutating func reset() {
        samples.removeAll()
        lastRawYaw = nil
        unwrappedYaw = 0
        quietUntil = -.infinity
    }

    /// Feed one sample. Returns `.nod` or `.shake` on the one sample where the gesture completes, otherwise nil.
    mutating func process(pitch: Double, yaw: Double, time: TimeInterval) -> WristGesture? {
        let pitchDeg = pitch * 180 / .pi
        let yawDeg = yaw * 180 / .pi

        if let last = samples.last, time - last.time > Tuning.maxGap || time < last.time {
            reset()
        }

        // Unwrap yaw so a turn through ±180° is a small step, not a jump of 360°.
        if let lastRaw = lastRawYaw {
            unwrappedYaw += Self.wrapped(yawDeg - lastRaw)
        } else {
            unwrappedYaw = yawDeg
            restPitch = pitchDeg
            restYaw = yawDeg
        }
        lastRawYaw = yawDeg

        // Slow average of the resting angle.
        if let last = samples.last {
            let alpha = 1 - exp(-(time - last.time) / Tuning.restTimeConstant)
            restPitch += alpha * (pitchDeg - restPitch)
            restYaw += alpha * (unwrappedYaw - restYaw)
        }

        samples.append(Sample(time: time, pitch: pitchDeg, yaw: unwrappedYaw, restPitch: restPitch))
        let keep = max(Tuning.nodWindow, Tuning.shakeWindow)
        samples.removeAll { time - $0.time > keep }

        guard time >= quietUntil else { return nil }

        let gesture: WristGesture? = if isNod(now: time) { .nod } else if isShake(now: time) { .shake } else { nil }
        if gesture != nil {
            quietUntil = time + Tuning.quiet
            samples.removeAll()
        }
        return gesture
    }

    private func window(_ length: TimeInterval, now: TimeInterval) -> ArraySlice<Sample> {
        let start = samples.firstIndex { now - $0.time <= length } ?? samples.endIndex
        return samples[start...]
    }

    private func isNod(now: TimeInterval) -> Bool {
        let w = window(Tuning.nodWindow, now: now)
        guard w.count >= 3, let first = w.first, let last = w.last else { return false }
        guard abs(first.pitch - first.restPitch) <= Tuning.settledPitch else { return false }
        guard range(w.map(\.yaw)) < Tuning.nodMaxYaw else { return false }

        // The biggest dip from the starting pitch, in either direction.
        let deviations = w.map { $0.pitch - first.pitch }
        guard let peak = deviations.max(by: { abs($0) < abs($1) }), abs(peak) >= Tuning.nodDip else { return false }
        // How far it still is from the start, measured along the dip (negative if it overshot).
        let remaining = (last.pitch - first.pitch) * (peak > 0 ? 1 : -1)
        return remaining <= abs(peak) * (1 - Tuning.nodReturnFraction)
    }

    private func isShake(now: TimeInterval) -> Bool {
        let w = window(Tuning.shakeWindow, now: now)
        guard w.count >= 3, let first = w.first, let last = w.last else { return false }
        guard range(w.map(\.pitch)) < Tuning.shakeMaxPitch else { return false }

        let deviations = w.map { $0.yaw - first.yaw }
        guard let swingIndex = deviations.indices.max(by: { abs(deviations[$0]) < abs(deviations[$1]) }) else { return false }
        let swing = deviations[swingIndex]
        guard abs(swing) >= Tuning.shakeSwing else { return false }
        // Back past the starting value, on the other side from the swing, after the swing.
        let current = last.yaw - first.yaw
        return swingIndex < deviations.endIndex - 1 && current * swing < 0
    }

    private func range(_ values: [Double]) -> Double {
        guard let lo = values.min(), let hi = values.max() else { return 0 }
        return hi - lo
    }

    /// An angle difference folded into -180...180.
    static func wrapped(_ degrees: Double) -> Double {
        var d = degrees.truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }
}
