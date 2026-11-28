import Foundation
import Testing
@testable import MagicTrickCam

struct MoveMatcherTests {
    private typealias Sample = (time: Double, rate: [Double])
    private static let sampleRate = 50.0

    private static func signal(
        seconds: Double, starts: [Double] = [], speed: Double = 1,
        gain: Double = 1, sideways: Bool = false
    ) -> [Sample] {
        var seed: UInt64 = 42
        func noise() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return (Double(seed >> 40) / 16_777_216 - 0.5) * 0.1
        }
        func bump(_ time: Double, start: Double, duration: Double) -> Double {
            let phase = (time - start) / duration
            guard (0...1).contains(phase) else { return 0 }
            let wave = sin(.pi * phase)
            return wave * wave
        }
        return (0...Int(seconds * sampleRate)).map { index in
            let time = Double(index) / sampleRate
            var x = 0.0
            var y = 0.0
            var z = 0.0
            for start in starts {
                let elapsed = (time - start) * speed
                if sideways {
                    y += 3 * bump(elapsed, start: 0, duration: 0.6)
                } else {
                    x += 3 * gain * bump(elapsed, start: 0, duration: 0.44)
                    z += 3 * gain * bump(elapsed, start: 0.16, duration: 0.44)
                }
            }
            return (time, [x + noise(), y + noise(), z + noise()])
        }
    }

    private static func recording(gain: Double = 1) -> MoveMatcher.Take {
        MoveMatcher.resample(signal(seconds: 2, starts: [0.2], gain: gain))
    }

    private static func fires(_ samples: [Sample], takes: [MoveMatcher.Take] = [MoveMatcherTests.recording()]) -> Int {
        var matcher = MoveMatcher(takes: takes)
        return samples.reduce(into: 0) { count, sample in
            if matcher.process(x: sample.rate[0], y: sample.rate[1], z: sample.rate[2], time: sample.time) {
                count += 1
            }
        }
    }

    @Test func recordedMoveFiresOnce() {
        #expect(Self.fires(Self.signal(seconds: 2, starts: [0.5])) == 1)
    }

    @Test func stillnessNeverFires() {
        #expect(Self.fires(Self.signal(seconds: 10)) == 0)
    }

    @Test func differentAxisNeverFires() {
        #expect(Self.fires(Self.signal(seconds: 2, starts: [0.5], sideways: true)) == 0)
    }

    @Test func fasterAndSlowerRepeatsBothFire() {
        #expect(Self.fires(Self.signal(seconds: 2, starts: [0.5], speed: 1.2)) == 1)
        #expect(Self.fires(Self.signal(seconds: 2, starts: [0.5], speed: 0.8)) == 1)
    }

    @Test func quietTimeIgnoresAnImmediateRepeat() {
        #expect(Self.fires(Self.signal(seconds: 3, starts: [0.5, 1.5])) == 1)
        #expect(Self.fires(Self.signal(seconds: 4, starts: [0.5, 2.5])) == 2)
    }

    @Test func tooStillRecordingIsRejected() {
        let take = MoveMatcher.resample(Self.signal(seconds: 2))
        #expect(MoveMatcher.isTooStill(take))
        #expect(!MoveMatcher(takes: [take]).hasMove)
    }

    @Test func moveInTheSecondSecondStillMatches() {
        let take = MoveMatcher.resample(Self.signal(seconds: 2, starts: [1.3]))
        #expect(MoveMatcher(takes: [take]).takes == [take])
        #expect(Self.fires(Self.signal(seconds: 2, starts: [0.5]), takes: [take]) == 1)
    }

    @Test func legacyTrimmedTakeStillMatches() {
        let legacy = MoveMatcher.trim(Self.recording())
        let matcher = MoveMatcher(takes: [legacy])
        #expect(matcher.takes.first?.count == 50)
        #expect(Self.fires(Self.signal(seconds: 2, starts: [0.5]), takes: matcher.takes) == 1)
    }

    @Test func motionAcrossBothSecondsMatches() {
        let take = MoveMatcher.resample(Self.signal(seconds: 2, starts: [0.05], speed: 0.31))
        #expect(MoveMatcher.trim(take).count > 25)
        #expect(Self.fires(Self.signal(seconds: 3, starts: [0.5], speed: 0.31), takes: [take]) == 1)
    }

    @Test func threeTakesMatchAFourthVariant() {
        let takes = [0.92, 1.02, 1.12].map { Self.recording(gain: $0) }
        let matcher = MoveMatcher(takes: takes)
        #expect(matcher.takes.count == 3)
        #expect(matcher.threshold.isFinite)
        #expect(matcher.threshold > 0)
        #expect(Self.fires(Self.signal(seconds: 2, starts: [0.5], gain: 1.05), takes: takes) == 1)
    }

    @Test func resamplesIrregularIntervalsFromTheFirstTimestamp() {
        let take = MoveMatcher.resample([
            (2.00, [0, 0, 0]),
            (2.03, [3, 6, 9]),
            (2.07, [7, 14, 21]),
            (3.00, [100, 200, 300]),
            (4.00, [200, 400, 600])
        ])
        #expect(take.count == 50)
        #expect(take.first == [0, 0, 0])
        #expect(abs(take[1][0] - 4) < 0.000_001)
        #expect(abs(take[24][2] - 288) < 0.000_001)
        #expect(abs(take[49][2] - 588) < 0.000_001)
    }
}
