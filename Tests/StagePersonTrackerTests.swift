import simd
import Testing
@testable import MagicTrickCam

struct StagePersonTrackerTests {
    private let width = 160
    private let height = 120
    private let home = SIMD3<Float>(0, 0.25, 0)
    private let performerTarget = SIMD3<Float>(1, 1.5, -2)

    @Test func personInMiddleGivesHeadAtTopAndDepth() throws {
        let head = try #require(headPoint(mask: personMask()))
        #expect(abs(head.z + 2) <= 0.05)
        #expect(abs(head.x) <= 0.1)
        #expect((Float(0.70)...Float(0.82)).contains(head.y))
    }

    @Test func raisedArmToTheSideDoesNotWin() throws {
        var mask = personMask()
        fill(&mask, columns: 120..<124, rows: 0..<60)
        let head = try #require(headPoint(mask: mask))
        #expect(head.y <= 0.85)
    }

    @Test func emptyMaskGivesNil() {
        let mask = [UInt8](repeating: 0, count: width * height)
        #expect(headPoint(mask: mask) == nil)
    }

    @Test func speckGivesNil() {
        var mask = [UInt8](repeating: 0, count: width * height)
        fill(&mask, columns: 78..<81, rows: 20..<23)
        #expect(headPoint(mask: mask) == nil)
    }

    @Test func depthSmallerThanMaskIsScaled() throws {
        let head = try #require(headPoint(mask: personMask(), depthWidth: 80, depthHeight: 60))
        #expect(abs(head.z + 2) <= 0.05)
    }

    @Test func targetAddsWorldLift() {
        let target = StagePersonTracker.target(
            headInCamera: SIMD3(0, 1, -2), cameraTransform: matrix_identity_float4x4
        )
        #expect(simd_distance(target, SIMD3(0, 1.3, -2)) < 0.001)
    }

    @Test func smootherConverges() throws {
        let (smoother, time) = convergedSmoother()
        let position = try #require(smoother.position)
        #expect(simd_distance(position, performerTarget) < 0.01)
        #expect(!smoother.isLost(at: time))
    }

    @Test func smootherIgnoresOneFrameJump() {
        let (initial, time) = convergedSmoother()
        var smoother = initial
        let jump = performerTarget + SIMD3<Float>(3, 0, 0)

        smoother.observe(jump, at: time + 0.1)
        #expect(smoother.goal == performerTarget)
        let position = smoother.advance(dt: 0.2, now: time + 0.3, home: home, start: .zero)
        smoother.observe(performerTarget, at: time + 0.3)

        #expect(simd_distance(position, performerTarget) < 0.05)
        #expect(smoother.goal == performerTarget)
    }

    @Test func smootherReportsLostAfterASecond() {
        let (initial, time) = convergedSmoother()
        var smoother = initial
        for reading in 1...12 {
            smoother.observe(nil, at: time + Double(reading) / 10)
        }
        #expect(smoother.isLost(at: time + 1.2))
        let position = smoother.advance(dt: 3, now: time + 4.2, home: home, start: .zero)
        #expect(simd_distance(position, home) < 0.02)
    }

    @Test func twoAgreeingJumpsAreAccepted() {
        var smoother = StagePersonSmoother(timeConstant: 0.18)
        let jump = performerTarget + SIMD3<Float>(3, 0, 0)
        smoother.observe(performerTarget, at: 0)
        smoother.observe(jump, at: 0.1)
        #expect(smoother.goal == performerTarget)
        smoother.observe(jump, at: 0.2)
        #expect(smoother.goal == jump)
    }

    private func personMask() -> [UInt8] {
        var mask = [UInt8](repeating: 0, count: width * height)
        fill(&mask, columns: 70..<90, rows: 20..<110)
        return mask
    }

    private func fill(_ mask: inout [UInt8], columns: Range<Int>, rows: Range<Int>) {
        for v in rows {
            for u in columns {
                mask[v * width + u] = 255
            }
        }
    }

    private func headPoint(mask: [UInt8], depthWidth: Int = 160, depthHeight: Int = 120) -> SIMD3<Float>? {
        let intrinsics = simd_float3x3(columns: (
            SIMD3(100, 0, 0), SIMD3(0, 100, 0), SIMD3(80, 60, 1)
        ))
        return StagePersonTracker.headPoint(
            mask: mask, maskWidth: width, maskHeight: height,
            depth: [Float](repeating: 2, count: depthWidth * depthHeight),
            depthWidth: depthWidth, depthHeight: depthHeight,
            intrinsics: intrinsics, imageResolution: SIMD2(Float(width), Float(height)),
            upInCamera: SIMD3(0, 1, 0)
        )
    }

    private func convergedSmoother() -> (StagePersonSmoother, Double) {
        var smoother = StagePersonSmoother(timeConstant: 0.18)
        smoother.observe(performerTarget, at: 0)
        for tick in 1...120 {
            let now = Double(tick) / 60
            if tick.isMultiple(of: 6) {
                smoother.observe(performerTarget, at: now)
            }
            smoother.advance(dt: 1.0 / 60, now: now, home: home, start: .zero)
        }
        return (smoother, 2)
    }
}
