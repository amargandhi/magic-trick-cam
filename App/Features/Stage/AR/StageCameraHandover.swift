import Foundation
import simd

nonisolated enum StageCameraHandover {
    /// Maps the same phone pose between two gravity-aligned worlds using its position and horizontal heading.
    ///
    /// An ARKit camera looks along its own -Z. The back camera looks out of the back of the phone, so the back
    /// of the phone faces -Z of its transform. The front camera looks out of the screen, so the back of the
    /// phone faces +Z of its transform. Using the same axis for both cameras turns every object half a circle
    /// round the phone, which puts it behind the back camera after a flip.
    ///
    /// Returns nil when the phone points nearly straight up or down and has no reliable heading.
    static func oldToNew(
        _ old: simd_float4x4, from oldCamera: StageCamera,
        _ new: simd_float4x4, to newCamera: StageCamera
    ) -> simd_float4x4? {
        guard let a = levelPose(old, camera: oldCamera), let b = levelPose(new, camera: newCamera) else { return nil }
        return b * simd_inverse(a)
    }

    /// The direction the back of the phone faces, flattened to the horizontal, or nil when it is near vertical.
    static func rearHeading(_ m: simd_float4x4, camera: StageCamera) -> SIMD3<Float>? {
        let z = m.columns.2
        let sign: Float = camera == .back ? -1 : 1
        let rear = SIMD3<Float>(sign * z.x, 0, sign * z.z)
        return simd_length(rear) > 0.1 ? simd_normalize(rear) : nil
    }

    private static func levelPose(_ m: simd_float4x4, camera: StageCamera) -> simd_float4x4? {
        guard let forward = rearHeading(m, camera: camera) else { return nil }
        let up = SIMD3<Float>(0, 1, 0)
        let right = simd_cross(forward, up)
        return simd_float4x4(columns: (SIMD4(right, 0), SIMD4(up, 0), SIMD4(-forward, 0), m.columns.3))
    }
}

#if DEBUG
/// Debug builds only: what each camera hand-over did, in Documents/handover-log.txt on the phone.
enum HandoverLog {
    static func append(_ line: String) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = folder.appendingPathComponent("handover-log.txt")
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}
#endif
