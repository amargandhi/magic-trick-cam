//  GestureDetectorTests.swift
//  Synthetic 50 Hz motion fed through GestureDetector. Real-wrist tuning still has to happen on a Watch.

import Foundation
import Testing
@testable import MagicTrickCam

struct GestureDetectorTests {
    private static let rate = 50.0
    private static let step = 1 / rate

    /// A wrist pose: hand elevation and forearm roll, in degrees.
    private struct Pose { var elevation: Double; var roll: Double }

    /// Drives the detector smoothly from `from` to `to` over `seconds`, with rotation rates that match the
    /// change (elevation about y, roll about x). Returns the gestures that fired.
    private static func move(
        _ detector: inout GestureDetector, from: Pose, to: Pose, seconds: Double, time: inout Double
    ) -> [WristGesture] {
        let samples = max(Int(seconds * rate), 1)
        let elevationRate = (to.elevation - from.elevation) / seconds * .pi / 180
        let rollRate = (to.roll - from.roll) / seconds * .pi / 180
        var fired: [WristGesture] = []
        for i in 1...samples {
            let f = Double(i) / Double(samples)
            let e = (from.elevation + (to.elevation - from.elevation) * f) * .pi / 180
            let r = (from.roll + (to.roll - from.roll) * f) * .pi / 180
            // Gravity points down in device axes; +x is towards the hand (handSign +1).
            let gx = -sin(e) * detector.handSign
            let gy = cos(e) * sin(r)
            let gz = -cos(e) * cos(r)
            time += step
            if let g = detector.process(gravityX: gx, gravityY: gy, gravityZ: gz,
                                        rotationX: rollRate, rotationY: elevationRate, rotationZ: 0,
                                        time: time) {
                fired.append(g)
            }
        }
        return fired
    }

    private static func hold(_ detector: inout GestureDetector, _ pose: Pose, seconds: Double, time: inout Double) -> [WristGesture] {
        move(&detector, from: pose, to: pose, seconds: seconds, time: &time)
    }

    private let down = Pose(elevation: -40, roll: 0)
    private let up = Pose(elevation: 50, roll: 0)
    private let level = Pose(elevation: 0, roll: 0)

    @Test func cleanRaiseFiresOnce() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        var fired = Self.hold(&d, down, seconds: 0.5, time: &t)
        fired += Self.move(&d, from: down, to: up, seconds: 0.6, time: &t)
        fired += Self.hold(&d, up, seconds: 1, time: &t)
        #expect(fired == [.raise])
    }

    @Test func raiseWorksWithMirroredWatch() {
        var d = GestureDetector(handSign: -1)
        var t = 0.0
        var fired = Self.hold(&d, down, seconds: 0.5, time: &t)
        fired += Self.move(&d, from: down, to: up, seconds: 0.6, time: &t)
        #expect(fired == [.raise])
    }

    @Test func lowerAndRaiseAgainFiresAgain() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        var fired = Self.hold(&d, down, seconds: 0.5, time: &t)
        fired += Self.move(&d, from: down, to: up, seconds: 0.6, time: &t)
        fired += Self.move(&d, from: up, to: down, seconds: 0.6, time: &t)
        fired += Self.move(&d, from: down, to: up, seconds: 0.6, time: &t)
        #expect(fired == [.raise, .raise])
    }

    @Test func raiseNeedsHandLowFirst() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        var fired = Self.hold(&d, level, seconds: 0.5, time: &t)
        fired += Self.move(&d, from: level, to: up, seconds: 0.6, time: &t)
        #expect(fired.isEmpty)
    }

    @Test func quarterRollFiresTurnOnce() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        var fired = Self.hold(&d, level, seconds: 0.5, time: &t)
        fired += Self.move(&d, from: level, to: Pose(elevation: 0, roll: 90), seconds: 0.4, time: &t)
        fired += Self.hold(&d, Pose(elevation: 0, roll: 90), seconds: 1, time: &t)
        #expect(fired == [.turn])
    }

    @Test func rollBackAfterCooldownFiresTurnAgain() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        let turned = Pose(elevation: 0, roll: 90)
        var fired = Self.move(&d, from: level, to: turned, seconds: 0.4, time: &t)
        fired += Self.hold(&d, turned, seconds: 1, time: &t)
        fired += Self.move(&d, from: turned, to: level, seconds: 0.4, time: &t)
        #expect(fired == [.turn, .turn])
    }

    @Test func immediateReturnStrokeDoesNotFireSecondTurn() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        let turned = Pose(elevation: 0, roll: 90)
        var fired = Self.move(&d, from: level, to: turned, seconds: 0.4, time: &t)
        fired += Self.move(&d, from: turned, to: level, seconds: 0.6, time: &t)
        fired += Self.hold(&d, level, seconds: 1, time: &t)
        #expect(fired == [.turn])
    }

    @Test func quickReachAboveLineDoesNotFireRaise() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        let peak = Pose(elevation: 30, roll: 0)
        var fired = Self.hold(&d, down, seconds: 0.5, time: &t)
        fired += Self.move(&d, from: down, to: peak, seconds: 0.3, time: &t)
        fired += Self.move(&d, from: peak, to: down, seconds: 0.3, time: &t)
        #expect(fired.isEmpty)
    }

    @Test func slowDriftFiresNothing() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        var fired = Self.move(&d, from: Pose(elevation: -5, roll: 0), to: Pose(elevation: 5, roll: 90), seconds: 4, time: &t)
        fired += Self.move(&d, from: Pose(elevation: 5, roll: 90), to: Pose(elevation: -5, roll: -30), seconds: 4, time: &t)
        #expect(fired.isEmpty)
    }

    @Test func raiseDoesNotFireTurn() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        var fired = Self.hold(&d, down, seconds: 0.5, time: &t)
        // A sloppy raise that also rolls the forearm 80°.
        fired += Self.move(&d, from: down, to: Pose(elevation: 50, roll: 80), seconds: 0.6, time: &t)
        fired += Self.hold(&d, Pose(elevation: 50, roll: 80), seconds: 1, time: &t)
        #expect(fired == [.raise])
    }

    @Test func turnDoesNotFireRaise() {
        var d = GestureDetector(handSign: 1)
        var t = 0.0
        let low = Pose(elevation: -20, roll: 0)
        var fired = Self.hold(&d, low, seconds: 0.5, time: &t)
        fired += Self.move(&d, from: low, to: Pose(elevation: -20, roll: 90), seconds: 0.4, time: &t)
        #expect(fired == [.turn])
    }

    @Test func gestureMessageRoundTrips() {
        let event = GestureEvent(source: UUID(), sequence: 7, gesture: .turn, date: Date(timeIntervalSince1970: 1_000))
        #expect(WatchMessage.decodeGesture(WatchMessage.encode(event)) == event)
        let frame = SensorFrame(date: .now, intensity: 0, elevation: 0, roll: 0)
        #expect(WatchMessage.decodeGesture(WatchMessage.encode(frame)) == nil)
    }
}
