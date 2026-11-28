import Foundation

/// Keeps the effect curves independent of the renderer so they can be tested directly.
nonisolated enum StageEffectMath {
    static func flyPosition(t: Float, from: SIMD3<Float>, control: SIMD3<Float>) -> SIMD3<Float> {
        let eased = easeOutCubic(t)
        let remaining = 1 - eased
        return from * (remaining * remaining) + control * (2 * remaining * eased)
    }

    static func flySpin(t: Float) -> Float {
        2 * .pi * (1 - easeOutCubic(t))
    }

    static func takeOffHeight(t: Float) -> Float {
        3 * (t * t * t)
    }

    static func takeOffSpin(t: Float) -> Float {
        3 * .pi * (t * t * t)
    }

    static func takeOffOpacity(t: Float) -> Float {
        let fadeStart: Float = 0.7
        return t <= fadeStart ? 1 : (1 - t) / (1 - fadeStart)
    }

    static func hoverHeight(time: Double, reduceMotion: Bool) -> Float {
        let riseDuration = 0.5
        let height: Float = 0.25
        if time < riseDuration { return height * Float(time / riseDuration) }
        if reduceMotion { return height }
        let phase = (time - riseDuration) * (2 * Double.pi / 2.4)
        return height + 0.03 * Float(sin(phase))
    }

    private static func easeOutCubic(_ t: Float) -> Float {
        let remaining = 1 - t
        return 1 - remaining * remaining * remaining
    }
}
