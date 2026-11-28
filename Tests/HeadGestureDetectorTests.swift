//  HeadGestureDetectorTests.swift
//  Synthetic head motion at 25 Hz (the AirPods rate) through HeadGestureDetector.

import Foundation
import Testing
@testable import MagicTrickCam

struct HeadGestureDetectorTests {
    private static let rate = 25.0

    /// One segment of motion: angles in degrees as a function of progress 0...1 through `seconds`.
    private struct Segment {
        var seconds: Double
        var pitch: (Double) -> Double
        var yaw: (Double) -> Double
    }

    private static func still(_ seconds: Double, pitch: Double = 0, yaw: Double = 0) -> Segment {
        Segment(seconds: seconds, pitch: { _ in pitch }, yaw: { _ in yaw })
    }

    /// Runs the segments one after another and returns every gesture with its time.
    private static func run(_ segments: [Segment]) -> [(WristGesture, Double)] {
        var detector = HeadGestureDetector()
        var fired: [(WristGesture, Double)] = []
        var t = 0.0
        for segment in segments {
            let steps = Int((segment.seconds * rate).rounded())
            for i in 0..<steps {
                let u = Double(i) / Double(max(steps - 1, 1))
                let yaw = HeadGestureDetector.wrapped(segment.yaw(u))   // as Core Motion reports it, within ±180
                if let g = detector.process(pitch: segment.pitch(u) * .pi / 180, yaw: yaw * .pi / 180, time: t) {
                    fired.append((g, t))
                }
                t += 1 / rate
            }
        }
        return fired
    }

    private static func nod(depth: Double = 20, yaw: Double = 0, wobble: Double = 2) -> Segment {
        Segment(seconds: 0.5, pitch: { depth * sin(.pi * $0) }, yaw: { yaw + wobble * sin(6 * .pi * $0) })
    }

    private static func shake(swing: Double = 25, yaw: Double = 0, wobble: Double = 2) -> Segment {
        Segment(seconds: 0.6, pitch: { wobble * sin(4 * .pi * $0) }, yaw: { yaw + swing * sin(2 * .pi * $0) })
    }

    @Test func nodFiresOnce() {
        let fired = Self.run([Self.still(1), Self.nod(depth: -20), Self.still(1.5)])
        #expect(fired.map(\.0) == [.nod])
    }

    @Test func nodFiresWhicheverWayPitchGoes() {
        let fired = Self.run([Self.still(1), Self.nod(depth: 20), Self.still(1.5)])
        #expect(fired.map(\.0) == [.nod])
    }

    @Test func shakeFiresOnce() {
        let fired = Self.run([Self.still(1), Self.shake(), Self.still(1.5)])
        #expect(fired.map(\.0) == [.shake])
    }

    @Test func shakeAcrossTheWrapFiresOnce() {
        let fired = Self.run([Self.still(1, yaw: 178), Self.shake(yaw: 178), Self.still(1.5, yaw: 178)])
        #expect(fired.map(\.0) == [.shake])
    }

    @Test func slowLookDownThatStaysFiresNothing() {
        let lookDown = Segment(seconds: 2, pitch: { -35 * (1 - cos(.pi * $0)) / 2 }, yaw: { _ in 0 })
        let fired = Self.run([Self.still(1), lookDown, Self.still(3, pitch: -35)])
        #expect(fired.isEmpty)
    }

    @Test func slowTurnFiresNothing() {
        // 170° to 260°, through the ±180° wrap.
        let turn = Segment(seconds: 3, pitch: { _ in 0 }, yaw: { 170 + 90 * (1 - cos(.pi * $0)) / 2 })
        let fired = Self.run([Self.still(1, yaw: 170), turn, Self.still(2, yaw: 260)])
        #expect(fired.isEmpty)
    }

    @Test func smallNodFiresNothing() {
        let fired = Self.run([Self.still(1), Self.nod(depth: 8), Self.still(1.5)])
        #expect(fired.isEmpty)
    }

    @Test func nodIsNotAShakeAndShakeIsNotANod() {
        #expect(!Self.run([Self.still(1), Self.nod(), Self.still(1.5)]).contains { $0.0 == .shake })
        #expect(!Self.run([Self.still(1), Self.shake(), Self.still(1.5)]).contains { $0.0 == .nod })
    }

    @Test func twoNodsTwoSecondsApartFireTwice() {
        let fired = Self.run([Self.still(1), Self.nod(), Self.still(1.5), Self.nod(), Self.still(1.5)])
        #expect(fired.map(\.0) == [.nod, .nod])
        if fired.count == 2 { #expect(abs(fired[1].1 - fired[0].1 - 2) < 0.1) }
    }

    @Test func quietAfterAGesture() {
        // A second nod straight after the first lands inside the 1 s of quiet.
        let fired = Self.run([Self.still(1), Self.nod(), Self.nod(), Self.still(1.5)])
        #expect(fired.map(\.0) == [.nod])
    }
}
