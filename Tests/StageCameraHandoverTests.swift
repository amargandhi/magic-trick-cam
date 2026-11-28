import simd
import Testing
@testable import MagicTrickCam

struct StageCameraHandoverTests {
    @Test func identicalPosesGiveTheIdentityMap() throws {
        let camera = pose(yaw: .pi / 3, position: [2, 1, -3])
        let map = try #require(StageCameraHandover.oldToNew(camera, camera))

        expectEqual(map, matrix_identity_float4x4)
    }

    @Test func yawAndTranslationKeepThePointInFrontAtTheSameHeight() throws {
        let oldCamera = pose(position: [1, 2, 3])
        let newCamera = pose(yaw: .pi / 2, position: [5, 2, -4])
        let oldPoint = SIMD4<Float>(1, 2, 2, 1)
        let newPoint = SIMD4<Float>(4, 2, -4, 1)
        let map = try #require(StageCameraHandover.oldToNew(oldCamera, newCamera))

        #expect(simd_length(map * oldPoint - newPoint) < 0.0001)
    }

    @Test func lookingThirtyDegreesDownGivesTheSameMapAsLookingLevel() throws {
        let oldCamera = pose(yaw: -.pi / 4, position: [1, 2, 3])
        let newCamera = pose(yaw: .pi / 3, position: [5, 3, -4])
        let pitch = pose(pitch: -.pi / 6)
        let levelMap = try #require(StageCameraHandover.oldToNew(oldCamera, newCamera))
        let pitchedOldMap = try #require(StageCameraHandover.oldToNew(oldCamera * pitch, newCamera))
        let pitchedNewMap = try #require(StageCameraHandover.oldToNew(oldCamera, newCamera * pitch))

        expectEqual(levelMap, pitchedOldMap)
        expectEqual(levelMap, pitchedNewMap)
    }

    @Test func pointingStraightDownHasNoHeading() {
        let straightDown = pose(pitch: -.pi / 2)

        #expect(StageCameraHandover.oldToNew(straightDown, matrix_identity_float4x4) == nil)
        #expect(StageCameraHandover.oldToNew(matrix_identity_float4x4, straightDown) == nil)
    }

    private func pose(yaw: Float = 0, pitch: Float = 0, position: SIMD3<Float> = .zero) -> simd_float4x4 {
        let heading = simd_quatf(angle: yaw, axis: [0, 1, 0])
        let tilt = simd_quatf(angle: pitch, axis: [1, 0, 0])
        var result = simd_float4x4(heading * tilt)
        result.columns.3 = SIMD4(position, 1)
        return result
    }

    private func expectEqual(_ actual: simd_float4x4, _ expected: simd_float4x4) {
        for column in 0..<4 {
            #expect(simd_length(actual[column] - expected[column]) < 0.0001)
        }
    }
}
