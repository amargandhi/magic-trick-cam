import Foundation
import simd

nonisolated enum StagePersonTracker {
    static let defaultLift: Float = 0.30

    /// Minimum valid person samples (mask >= 128 with depth in 0.3...8 m) before a head is reported.
    static let minimumSamples = 30

    /// Top of the performer's head in camera space, in metres (x right, y up, camera looks down -z).
    /// Mask and depth are row-major and may have different sizes. Mask pixel centres scale to
    /// the camera image, whose resolution matches the supplied intrinsics.
    /// upInCamera is world up in camera space, independent of the sensor's orientation.
    static func headPoint(mask: [UInt8], maskWidth: Int, maskHeight: Int,
                          depth: [Float], depthWidth: Int, depthHeight: Int,
                          intrinsics: simd_float3x3, imageResolution: SIMD2<Float>,
                          upInCamera: SIMD3<Float>) -> SIMD3<Float>? {
        guard maskWidth > 0, maskHeight > 0, depthWidth > 0, depthHeight > 0 else { return nil }
        let (maskCount, maskOverflow) = maskWidth.multipliedReportingOverflow(by: maskHeight)
        let (depthCount, depthOverflow) = depthWidth.multipliedReportingOverflow(by: depthHeight)
        guard !maskOverflow, !depthOverflow, maskCount == mask.count, depthCount == depth.count else {
            return nil
        }

        let fx = intrinsics[0][0], fy = intrinsics[1][1]
        let cx = intrinsics[2][0], cy = intrinsics[2][1]
        let upLength = simd_length(upInCamera)
        guard fx.isFinite, fx > 0, fy.isFinite, fy > 0, cx.isFinite, cy.isFinite,
              imageResolution.x.isFinite, imageResolution.x > 0,
              imageResolution.y.isFinite, imageResolution.y > 0,
              upLength.isFinite, upLength > 0 else { return nil }

        let up = upInCamera / upLength
        var sideways = simd_cross(up, SIMD3<Float>(0, 0, -1))
        if simd_length(sideways) < 1e-3 {
            sideways = simd_cross(up, SIMD3<Float>(1, 0, 0))
        }
        let side = simd_normalize(sideways)

        let imageScale = imageResolution / SIMD2(Float(maskWidth), Float(maskHeight))
        var samples: [(point: SIMD3<Float>, height: Float, lateral: Float)] = []
        for v in 0..<maskHeight {
            let depthV = min(v * depthHeight / maskHeight, depthHeight - 1)
            let imageY = (Float(v) + 0.5) * imageScale.y
            for u in 0..<maskWidth where mask[v * maskWidth + u] >= 128 {
                let depthU = min(u * depthWidth / maskWidth, depthWidth - 1)
                let z = depth[depthV * depthWidth + depthU]
                guard z.isFinite, (0.3...8).contains(z) else { continue }

                let imageX = (Float(u) + 0.5) * imageScale.x
                let x = (imageX - cx) / fx * z
                let y = -(imageY - cy) / fy * z
                let point = SIMD3(x, y, -z)
                samples.append((point, simd_dot(point, up), simd_dot(point, side)))
            }
        }
        guard samples.count >= minimumSamples else { return nil }

        let centre = median(samples.map { $0.lateral })
        let centralSamples = samples.filter { abs($0.lateral - centre) <= 0.25 }
        let column = centralSamples.count >= minimumSamples / 2 ? centralSamples : samples

        let heights = column.map { $0.height }.sorted()
        let top = heights[Int(Float(heights.count - 1) * 0.95)]
        let head = column.filter { $0.height >= top - 0.20 }
        let centreOfHead = SIMD3(
            median(head.map { $0.point.x }),
            median(head.map { $0.point.y }),
            median(head.map { $0.point.z })
        )
        return centreOfHead + up * (top - simd_dot(centreOfHead, up))
    }

    /// World-space point `lift` metres above a camera-space point.
    static func target(headInCamera: SIMD3<Float>, cameraTransform: simd_float4x4,
                       lift: Float = defaultLift) -> SIMD3<Float> {
        let world = cameraTransform * SIMD4(headInCamera, 1)
        return SIMD3(world.x, world.y, world.z) + SIMD3(0, lift, 0)
    }

    private static func median(_ values: [Float]) -> Float {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}

nonisolated struct StagePersonSmoother {
    var timeConstant: Double
    var maxJump: Float = 1.5
    var lostAfter: Double = 1.0
    private(set) var position: SIMD3<Float>?
    private(set) var goal: SIMD3<Float>?
    private var pending: SIMD3<Float>?
    private var lastSeen: Double?

    init(timeConstant: Double, maxJump: Float = 1.5, lostAfter: Double = 1.0) {
        self.timeConstant = timeConstant
        self.maxJump = maxJump
        self.lostAfter = lostAfter
    }

    /// Feed a reading taken at a monotonic time in seconds. Missing readings leave last-seen alone.
    mutating func observe(_ target: SIMD3<Float>?, at time: Double) {
        guard let target else { return }
        if let goal, !isLost(at: time), simd_distance(target, goal) > maxJump {
            guard let pending, simd_distance(target, pending) <= maxJump else {
                pending = target
                return
            }
        }

        goal = target
        lastSeen = time
        pending = nil
    }

    func isLost(at now: Double) -> Bool {
        guard let lastSeen else { return true }
        return now - lastSeen >= lostAfter
    }

    /// Move towards the latest accepted target, or home when tracking is lost.
    @discardableResult
    mutating func advance(dt: Double, now: Double, home: SIMD3<Float>, start: SIMD3<Float>) -> SIMD3<Float> {
        let destination = isLost(at: now) ? home : (goal ?? home)
        let current = position ?? start
        let next: SIMD3<Float>
        if timeConstant <= 0 {
            next = destination
        } else {
            let fraction = Float(1 - exp(-dt / timeConstant))
            next = current + (destination - current) * fraction
        }
        position = next
        return next
    }

    mutating func reset() {
        position = nil
        goal = nil
        pending = nil
        lastSeen = nil
    }
}
