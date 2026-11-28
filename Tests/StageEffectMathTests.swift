import Testing
@testable import MagicTrickCam

struct StageEffectMathTests {
    @Test func flyStartsOffstageAndLandsAtTheAnchor() {
        let from: SIMD3<Float> = [1.4, 1.2, 0]
        let control: SIMD3<Float> = [0.7, 1.4, 0]
        #expect(StageEffectMath.flyPosition(t: 0, from: from, control: control) == from)
        #expect(StageEffectMath.flyPosition(t: 1, from: from, control: control) == .zero)
        #expect(StageEffectMath.flySpin(t: 1) == 0)
    }

    @Test func takeOffHeightNeverDecreases() {
        #expect(StageEffectMath.takeOffHeight(t: 0) == 0)
        #expect(StageEffectMath.takeOffHeight(t: 1) == 3)
        let heights = (0...100).map { StageEffectMath.takeOffHeight(t: Float($0) / 100) }
        for (previous, next) in zip(heights, heights.dropFirst()) {
            #expect(previous <= next)
        }
    }

    @Test func takeOffFadesNearTheEnd() {
        #expect(StageEffectMath.takeOffOpacity(t: 0.5) == 1)
        #expect(StageEffectMath.takeOffOpacity(t: 1) == 0)
    }

    @Test func hoverRisesThenBobsOrHolds() {
        #expect(StageEffectMath.hoverHeight(time: 0, reduceMotion: false) == 0)
        let height = StageEffectMath.hoverHeight(time: 10, reduceMotion: false)
        #expect((Float(0.22)...Float(0.28)).contains(height))
        #expect(StageEffectMath.hoverHeight(time: 10, reduceMotion: true) == 0.25)
    }
}
