import simd

nonisolated enum StageCameraHandover {
    /// Maps the same phone pose between gravity-aligned worlds using its horizontal heading.
    /// Returns nil when the phone points nearly straight up or down and has no reliable heading.
    static func oldToNew(_ old: simd_float4x4, _ new: simd_float4x4) -> simd_float4x4? {
        func levelPose(_ m: simd_float4x4) -> simd_float4x4? {
            let z = m.columns.2
            let rear = SIMD3<Float>(-z.x, 0, -z.z)
            guard simd_length(rear) > 0.1 else { return nil }
            let up = SIMD3<Float>(0, 1, 0)
            let forward = simd_normalize(rear)
            let right = simd_cross(forward, up)
            return simd_float4x4(columns: (SIMD4(right, 0), SIMD4(up, 0), SIMD4(-forward, 0), m.columns.3))
        }
        guard let a = levelPose(old), let b = levelPose(new) else { return nil }
        return b * simd_inverse(a)
    }
}
