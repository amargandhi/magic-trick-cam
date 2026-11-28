import ARKit

/// Reads ARKit's people-occlusion buffers and returns the world target above the performer's head.
enum StagePersonFrameReader {
    /// Sample every `step`-th pixel of the segmentation buffer.
    static func worldTarget(from frame: ARFrame, step: Int = 4) -> SIMD3<Float>? {
        guard step > 0, let segmentation = frame.segmentationBuffer,
              let estimatedDepth = frame.estimatedDepthData,
              CVPixelBufferGetPixelFormatType(segmentation) == kCVPixelFormatType_OneComponent8 else {
            return nil
        }

        let isHalfPrecision: Bool
        switch CVPixelBufferGetPixelFormatType(estimatedDepth) {
        case kCVPixelFormatType_DepthFloat32, kCVPixelFormatType_OneComponent32Float:
            isHalfPrecision = false
        case kCVPixelFormatType_DepthFloat16, kCVPixelFormatType_OneComponent16Half:
            isHalfPrecision = true
        default:
            return nil
        }
        let depthPixelSize = isHalfPrecision ? MemoryLayout<UInt16>.size : MemoryLayout<Float32>.size

        let segWidth = CVPixelBufferGetWidth(segmentation)
        let segHeight = CVPixelBufferGetHeight(segmentation)
        let depthWidth = CVPixelBufferGetWidth(estimatedDepth)
        let depthHeight = CVPixelBufferGetHeight(estimatedDepth)
        let maskWidth = segWidth / step
        let maskHeight = segHeight / step
        guard maskWidth > 0, maskHeight > 0, depthWidth > 0, depthHeight > 0 else { return nil }

        guard CVPixelBufferLockBaseAddress(segmentation, .readOnly) == kCVReturnSuccess else { return nil }
        defer { _ = CVPixelBufferUnlockBaseAddress(segmentation, .readOnly) }
        guard CVPixelBufferLockBaseAddress(estimatedDepth, .readOnly) == kCVReturnSuccess else { return nil }
        defer { _ = CVPixelBufferUnlockBaseAddress(estimatedDepth, .readOnly) }
        guard let segBase = CVPixelBufferGetBaseAddress(segmentation),
              let depthBase = CVPixelBufferGetBaseAddress(estimatedDepth) else { return nil }
        let segStride = CVPixelBufferGetBytesPerRow(segmentation)
        let depthStride = CVPixelBufferGetBytesPerRow(estimatedDepth)

        let count = maskWidth * maskHeight
        var mask = [UInt8](repeating: 0, count: count)
        var depth = [Float](repeating: 0, count: count)
        for j in 0..<maskHeight {
            let segY = j * step
            let depthY = min(segY * depthHeight / segHeight, depthHeight - 1)
            let segRow = segBase.advanced(by: segY * segStride)
            let depthRow = depthBase.advanced(by: depthY * depthStride)
            for i in 0..<maskWidth {
                let index = j * maskWidth + i
                let segX = i * step
                let depthX = min(segX * depthWidth / segWidth, depthWidth - 1)
                let depthOffset = depthX * depthPixelSize
                mask[index] = segRow.load(fromByteOffset: segX, as: UInt8.self)
                if isHalfPrecision {
                    let bits = depthRow.loadUnaligned(fromByteOffset: depthOffset, as: UInt16.self)
                    depth[index] = Float(Float16(bitPattern: bits))
                } else {
                    depth[index] = depthRow.loadUnaligned(fromByteOffset: depthOffset, as: Float32.self)
                }
            }
        }

        let camera = frame.camera
        let transform = camera.transform
        let up = simd_normalize(SIMD3(transform.columns.0.y, transform.columns.1.y, transform.columns.2.y))
        let resolution = SIMD2(Float(camera.imageResolution.width), Float(camera.imageResolution.height))
        let head = StagePersonTracker.headPoint(
            mask: mask, maskWidth: maskWidth, maskHeight: maskHeight,
            depth: depth, depthWidth: maskWidth, depthHeight: maskHeight,
            intrinsics: camera.intrinsics, imageResolution: resolution, upInCamera: up
        )
        return head.map { StagePersonTracker.target(headInCamera: $0, cameraTransform: transform) }
    }
}
