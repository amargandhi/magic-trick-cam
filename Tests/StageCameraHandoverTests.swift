import simd
import Testing
@testable import MagicTrickCam

struct StageCameraHandoverTests {
    @Test func identicalPosesGiveTheIdentityMap() throws {
        let camera = pose(yaw: .pi / 3, position: [2, 1, -3])
        let map = try #require(StageCameraHandover.oldToNew(camera, from: .back, camera, to: .back))

        expectEqual(map, matrix_identity_float4x4)
    }

    @Test func yawAndTranslationKeepThePointInFrontAtTheSameHeight() throws {
        let oldCamera = pose(position: [1, 2, 3])
        let newCamera = pose(yaw: .pi / 2, position: [5, 2, -4])
        let oldPoint = SIMD4<Float>(1, 2, 2, 1)
        let newPoint = SIMD4<Float>(4, 2, -4, 1)
        let map = try #require(StageCameraHandover.oldToNew(oldCamera, from: .back, newCamera, to: .back))

        #expect(simd_length(map * oldPoint - newPoint) < 0.0001)
    }

    @Test func lookingThirtyDegreesDownGivesTheSameMapAsLookingLevel() throws {
        let oldCamera = pose(yaw: -.pi / 4, position: [1, 2, 3])
        let newCamera = pose(yaw: .pi / 3, position: [5, 3, -4])
        let pitch = pose(pitch: -.pi / 6)
        let levelMap = try #require(StageCameraHandover.oldToNew(oldCamera, from: .back, newCamera, to: .back))
        let pitchedOldMap = try #require(StageCameraHandover.oldToNew(oldCamera * pitch, from: .back, newCamera, to: .back))
        let pitchedNewMap = try #require(StageCameraHandover.oldToNew(oldCamera, from: .back, newCamera * pitch, to: .back))

        expectEqual(levelMap, pitchedOldMap)
        expectEqual(levelMap, pitchedNewMap)
    }

    @Test func pointingStraightDownHasNoHeading() {
        let straightDown = pose(pitch: -.pi / 2)

        #expect(StageCameraHandover.oldToNew(straightDown, from: .back, matrix_identity_float4x4, to: .back) == nil)
        #expect(StageCameraHandover.oldToNew(matrix_identity_float4x4, from: .back, straightDown, to: .back) == nil)
    }

    /// The front camera looks the opposite way from the back camera on the same phone.
    private func frontCamera(for backCamera: simd_float4x4) -> simd_float4x4 {
        backCamera * simd_float4x4(simd_quatf(angle: .pi, axis: [0, 1, 0]))
    }

    @Test func flippingToTheFrontCameraOnAStillPhoneChangesNothing() throws {
        let back = pose(yaw: .pi / 5, pitch: -.pi / 12, position: [1, 1.4, -2])
        let map = try #require(StageCameraHandover.oldToNew(back, from: .back, frontCamera(for: back), to: .front))

        expectEqual(map, matrix_identity_float4x4)
    }

    @Test func positiveTurnKeepsTheObjectInPlaceAfterAFlip() throws {
        let turn: Float = .pi / 9
        let distance: Float = 3.4
        let back = pose(position: [1, 1.5, -2])
        let turned = back * pose(yaw: turn)
        let newWorld = pose(yaw: -.pi / 2, position: [3, 0, -1])
        let front = newWorld * frontCamera(for: turned)
        let oldPoint = back * SIMD4<Float>(0, 0, distance, 1)
        let expected = newWorld * oldPoint

        let corrected = try #require(StageCameraHandover.oldToNew(back, from: .back, front, to: .front, turnedBy: turn))
        let uncorrected = try #require(StageCameraHandover.oldToNew(back, from: .back, front, to: .front, turnedBy: 0))

        #expect(simd_distance(corrected * oldPoint, expected) < 0.0001)
        let expectedError = 2 * distance * sin(turn / 2)
        #expect(abs(simd_distance(uncorrected * oldPoint, expected) - expectedError) < 0.0001)
    }

    @Test func explicitZeroTurnMatchesTheDefaultExactly() throws {
        let oldCamera = pose(position: [1, 2, 3])
        let newCamera = pose(yaw: .pi / 2, position: [5, 2, -4])
        let defaultMap = try #require(StageCameraHandover.oldToNew(oldCamera, from: .back, newCamera, to: .back))
        let zeroTurnMap = try #require(StageCameraHandover.oldToNew(oldCamera, from: .back, newCamera, to: .back, turnedBy: 0))

        for column in 0..<4 {
            #expect(zeroTurnMap[column] == defaultMap[column])
        }
    }

    @Test func anObjectOnTheScreenSideIsInFrontOfTheFrontCameraAfterAFlip() throws {
        // The person has turned round: the rocket is on the screen side of the phone, two metres away.
        let back = pose(yaw: .pi / 3, position: [0.5, 1.5, 1])
        let rocketOld = back * SIMD4<Float>(0, -0.5, 2, 1)
        // The new session has its own origin and heading.
        let newWorld = pose(yaw: -.pi / 2, position: [3, 0, -1])
        let front = newWorld * frontCamera(for: back)
        let map = try #require(StageCameraHandover.oldToNew(back, from: .back, front, to: .front))

        let inFrontCamera = simd_inverse(front) * (map * rocketOld)
        #expect(abs(inFrontCamera.z + 2) < 0.001)      // two metres in front of the lens (-Z)
        #expect(abs(inFrontCamera.y + 0.5) < 0.001)    // same height
        #expect(abs(inFrontCamera.x) < 0.001)

        // Going back again returns it to where it was.
        let back2 = pose(yaw: 1, position: [-2, 0.2, 4]) * back
        let mapBack = try #require(StageCameraHandover.oldToNew(front, from: .front, back2, to: .back))
        let inBackCamera = simd_inverse(back2) * (mapBack * map * rocketOld)
        #expect(simd_length(inBackCamera - SIMD4<Float>(0, -0.5, 2, 1)) < 0.001)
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
