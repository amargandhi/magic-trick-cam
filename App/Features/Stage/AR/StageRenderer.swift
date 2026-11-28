//  StageRenderer.swift
//  The one ARView for the whole app run, and the `StageRendering` implementation behind `StageView`.
//  On a device: ARKit world tracking, coaching overlay, a reticle that follows a raycast from the screen centre.
//  In the Simulator ARKit does not exist, so a non-AR camera looks at a plain floor and items go in a tidy row.

import ARKit
import Combine
import RealityKit
import UIKit

final class StageRenderer: NSObject, StageRendering {
    /// One renderer and one ARView for the app's lifetime, even if SwiftUI rebuilds `StageView`.
    static let shared = StageRenderer()

    private(set) lazy var container: UIView = makeContainer()
    private var arView: ARView!
    private weak var store: StageStore?

    private struct Placed {
        let anchor: AnchorEntity
        /// Holds the model so effects can move it without moving the anchor.
        let content: Entity
        let highlight: Entity
        let kind: ItemKind
        var effect: Effect
        /// Backgrounds only: moved every frame so the image fills the frame, far behind everything else.
        var mover: Entity?
        var visible = false
        var hoverTime: Double = 0
        /// Follow me only: where the object hangs, smoothed, in world space.
        var follower = StagePersonSmoother(timeConstant: 0.18)
    }

    private struct Tween {
        enum Kind {
            case scaleIn, scaleOut, fadeIn(from: Float), fadeOut(to: Float)
            case fly(from: SIMD3<Float>, control: SIMD3<Float>), takeOff
            case curtainIn(from: Float), curtainOut(from: Float)
        }
        var kind: Kind
        var duration: Double
        var elapsed: Double = 0
        var completion: (() -> Void)?
    }

    private var placed: [UUID: Placed] = [:]
    private var tweens: [UUID: Tween] = [:]
    private var sparkles: [StageSparkle] = []
    private var mode: StageMode = .setup
    private var activeCamera: StageCamera = .back
    private var selection: UUID?
    private var reticle: AnchorEntity?
    private var updates: (any Cancellable)?
    /// A hidden object during setup: solid enough to see clearly in a real room, but visibly not "on".
    private let ghostOpacity: Float = 0.8
    /// How far away a virtual background is drawn, in metres: beyond the performer and every placed object,
    /// so people (ARKit people occlusion) and objects always appear in front of it.
    private let backgroundDistance: Float = 20
    /// The background is drawn a little larger than the frame, so its edge never shows while the phone moves.
    private let backgroundOverscan: Float = 1.15
    private let curtainTravel = StageItemBuilder.backgroundAspect / 2 + 0.1
    /// Seconds since launch, summed from frame updates: the clock for Follow me readings.
    private var clock: Double = 0
    private var lastPersonReading: Double = -.infinity
    /// Follow me reads the people-occlusion buffers at most this often.
    private let personReadingInterval: Double = 0.1

    #if targetEnvironment(simulator)
    private var cameraPosition = SIMD3<Float>(0, 1.35, 3.4)
    private var objectSlot = 0
    private var simulatorFloor: Entity?
    #else
    private var lastHit: ARRaycastResult?
    private weak var coachingOverlay: ARCoachingOverlayView?
    private var isHandingOver = false
    private let motionBridge = StageMotionBridge()
    #endif

    // MARK: Attach

    func attach(to store: StageStore) {
        guard self.store !== store else { return }
        // A different store means a fresh stage: clear anything the old one placed.
        for id in placed.keys { remove(id) }
        self.store = store
        _ = container
        store.attach(self)
        #if targetEnvironment(simulator)
        store.canPlace = activeCamera == .back
        #endif
    }

    // MARK: Setup

    private func makeContainer() -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        #if targetEnvironment(simulator)
        let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        #else
        let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        #endif
        self.arView = arView
        arView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(arView)
        NSLayoutConstraint.activate([
            arView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            arView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            arView.topAnchor.constraint(equalTo: view.topAnchor),
            arView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        arView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap(_:))))

        #if targetEnvironment(simulator)
        buildSimulatorScene()
        #else
        motionBridge.start()
        startSession(in: view)
        buildReticle()
        #endif
        Task { await StageItemBuilder.warmUp() }

        updates = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.tick(event.deltaTime)
        }
        return view
    }

    #if targetEnvironment(simulator)
    private func buildSimulatorScene() {
        arView.environment.background = .color(UIColor(white: 0.18, alpha: 1))
        let world = AnchorEntity(world: .zero)

        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 50
        camera.look(at: [0, 0.2, -0.3], from: cameraPosition, relativeTo: nil)
        world.addChild(camera)

        var floorMaterial = PhysicallyBasedMaterial()
        floorMaterial.baseColor = .init(tint: UIColor(white: 0.42, alpha: 1))
        floorMaterial.roughness = 0.9
        let floor = ModelEntity(mesh: .generatePlane(width: 10, depth: 10), materials: [floorMaterial])
        world.addChild(floor)
        simulatorFloor = floor

        let sun = DirectionalLight()
        sun.light.intensity = 3000
        sun.look(at: .zero, from: [1.5, 3, 2], relativeTo: nil)
        world.addChild(sun)
        let fill = DirectionalLight()
        fill.light.intensity = 1200
        fill.look(at: .zero, from: [-2, 2, 1], relativeTo: nil)
        world.addChild(fill)

        arView.scene.addAnchor(world)
    }
    #else
    private func worldTrackingConfiguration() -> ARWorldTrackingConfiguration {
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        config.environmentTexturing = .automatic
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        return config
    }

    private func startSession(in view: UIView) {
        arView.session.run(worldTrackingConfiguration(), options: [])
        updateRoomOcclusion()

        let coaching = ARCoachingOverlayView()
        coachingOverlay = coaching
        coaching.session = arView.session
        coaching.goal = .horizontalPlane
        coaching.activatesAutomatically = true
        coaching.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(coaching)
        NSLayoutConstraint.activate([
            coaching.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            coaching.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            coaching.topAnchor.constraint(equalTo: view.topAnchor),
            coaching.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func buildReticle() {
        guard let mesh = StageItemBuilder.ringMesh(inner: 0.075, outer: 0.09) else { return }
        let ring = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: UIColor(white: 1, alpha: 0.9))])
        let anchor = AnchorEntity(world: .zero)
        anchor.addChild(ring)
        anchor.isEnabled = false
        arView.scene.addAnchor(anchor)
        reticle = anchor
    }

    /// Existing plane geometry first, then an estimated plane.
    private func raycastFromCentre() -> ARRaycastResult? {
        guard let frame = arView.session.currentFrame, case .normal = frame.camera.trackingState else { return nil }
        let centre = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        return arView.raycast(from: centre, allowing: .existingPlaneGeometry, alignment: .horizontal).first
            ?? arView.raycast(from: centre, allowing: .estimatedPlane, alignment: .horizontal).first
    }

    private func updateReticle() {
        guard activeCamera == .back, !isHandingOver else { return }
        let hit = mode == .setup ? raycastFromCentre() : nil
        lastHit = hit
        if let hit, let reticle {
            // The hit's Y axis is the surface normal; lift 1 mm so the ring never flickers into the surface.
            var transform = hit.worldTransform
            let normal = SIMD3<Float>(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z)
            transform.columns.3 += SIMD4<Float>(normal * 0.001, 0)
            reticle.setTransformMatrix(transform, relativeTo: nil)
            reticle.isEnabled = true
        } else {
            reticle?.isEnabled = false
        }
        let canPlace = hit != nil
        if store?.canPlace != canPlace { store?.canPlace = canPlace }
    }
    #endif

    // MARK: Frame loop

    private var scanClock = 0.0

    /// Publish how well the room is mapped, twice a second, so the scene step can coach the person.
    private func updateScan(_ dt: Double) {
        scanClock += dt
        guard scanClock >= 0.5 else { return }
        scanClock = 0
        #if targetEnvironment(simulator)
        let scan: StageScan = .ready
        #else
        if let arView {
            let showsRoomMesh = store?.showsRoomMesh == true && placed.isEmpty && mode == .setup
                && activeCamera == .back && !isHandingOver
                && ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
            if showsRoomMesh != arView.debugOptions.contains(.showSceneUnderstanding) {
                if showsRoomMesh {
                    arView.debugOptions.insert(.showSceneUnderstanding)
                } else {
                    arView.debugOptions.remove(.showSceneUnderstanding)
                }
            }
        }
        guard activeCamera == .back, !isHandingOver else { return }
        let scan: StageScan
        if let frame = arView.session.currentFrame, case .normal = frame.camera.trackingState {
            switch frame.worldMappingStatus {
            case .mapped, .extending: scan = .ready
            default: scan = .moreNeeded
            }
        } else {
            scan = .starting
        }
        #endif
        if store?.scan != scan { store?.scan = scan }
        #if !targetEnvironment(simulator)
        // Are the placed objects behind the back camera, on the screen side? (Camera space: +Z is behind the lens.)
        var onScreenSide = true
        let objects = placed.values.filter { $0.mover == nil }
        if !objects.isEmpty, let frame = arView.session.currentFrame {
            let view = simd_inverse(frame.camera.transform)
            let depth = objects.reduce(Float(0)) { sum, entry in
                let world = entry.anchor.position(relativeTo: nil)
                return sum + (view * SIMD4<Float>(world, 1)).z
            } / Float(objects.count)
            onScreenSide = depth > 0.15
        }
        if store?.itemsOnScreenSide != onScreenSide { store?.itemsOnScreenSide = onScreenSide }
        #endif
    }

    private func tick(_ dt: Double) {
        updateScan(dt)
        #if !targetEnvironment(simulator)
        updateReticle()
        #endif
        layoutBackgrounds()
        clock += dt
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        if reduceMotion {
            clearSparkles()
        } else {
            for index in sparkles.indices { sparkles[index].advance(by: dt) }
            sparkles.removeAll { sparkle in
                guard sparkle.age >= sparkle.lifetime else { return false }
                sparkle.root.removeFromParent()
                return true
            }
        }
        updateFollowers(dt, reduceMotion: reduceMotion)
        updateNightSky(dt, reduceMotion: reduceMotion)
        for (id, var item) in placed {
            guard item.mover == nil, item.visible, item.effect == .float, tweens[id] == nil else { continue }
            item.hoverTime += dt
            item.content.position.y = StageEffectMath.hoverHeight(time: item.hoverTime, reduceMotion: reduceMotion)
            if !reduceMotion {
                let angle = Float(item.hoverTime * 0.35)
                item.content.orientation = simd_quatf(angle: angle, axis: [0, 1, 0])
            }
            placed[id] = item
        }
        for (id, var tween) in tweens {
            guard let item = placed[id] else { tweens[id] = nil; continue }
            if reduceMotion {
                switch tween.kind {
                case .curtainIn:
                    setCurtainOffset(0, on: item.content)
                    tween = Tween(kind: .fadeIn(from: 0), duration: 0.35, completion: tween.completion)
                case .curtainOut:
                    setCurtainOffset(0, on: item.content)
                    tween = Tween(kind: .fadeOut(to: 0), duration: 0.3, completion: tween.completion)
                default: break
                }
            }
            tween.elapsed += dt
            let t = Float(min(1, tween.elapsed / tween.duration))
            switch tween.kind {
            case .scaleIn: item.content.scale = SIMD3(repeating: max(0.01, Self.easeOutBack(t)))
            case .scaleOut: item.content.scale = SIMD3(repeating: max(0.01, 1 - t * t))
            case let .fadeIn(from): setOpacity(from + (1 - from) * t, on: item.content)
            case let .fadeOut(to): setOpacity(1 + (to - 1) * t, on: item.content)
            case let .curtainIn(from): setCurtainOffset(from * (1 - t) * (1 - t), on: item.content)
            case let .curtainOut(from): setCurtainOffset(from + (curtainTravel - from) * t * t, on: item.content)
            case let .fly(from, control):
                item.content.position = StageEffectMath.flyPosition(t: t, from: from, control: control)
                item.content.orientation = simd_quatf(angle: StageEffectMath.flySpin(t: t), axis: [0, 1, 0])
            case .takeOff:
                item.content.position.y = StageEffectMath.takeOffHeight(t: t)
                item.content.orientation = simd_quatf(angle: StageEffectMath.takeOffSpin(t: t), axis: [0, 1, 0])
                setOpacity(StageEffectMath.takeOffOpacity(t: t), on: item.content)
            }
            if t >= 1 {
                tweens[id] = nil
                tween.completion?()
            } else {
                tweens[id] = tween
            }
        }
    }

    private func updateNightSky(_ dt: Double, reduceMotion: Bool) {
        for (id, var item) in placed where item.kind == .starfield && item.content.isEnabled {
            guard reduceMotion || (item.visible && tweens[id] == nil) else { continue }
            guard let panel = item.content.children.first?.children.first else { continue }
            if reduceMotion {
                panel.position.x = 0
                item.hoverTime = 0
            } else {
                item.hoverTime += dt
                let phase = item.hoverTime * 2 * .pi / 20
                panel.position.x = StageItemBuilder.backgroundAspect * 0.03 * Float(sin(phase))
            }
            placed[id] = item
        }
    }

    /// Follow me: hang above the performer's head, or hover above the object's own spot when nobody is seen.
    /// With no people-occlusion buffers (Simulator, older phones) nobody is ever seen, so it hovers like Float.
    private func updateFollowers(_ dt: Double, reduceMotion: Bool) {
        let followers = placed.filter { $0.value.mover == nil && $0.value.visible && ($0.value.effect == .followMe || $0.value.kind.isAccessory) && tweens[$0.key] == nil }
        guard !followers.isEmpty else { return }
        var reading: SIMD3<Float>?
        var hasReading = false
        #if !targetEnvironment(simulator)
        if clock - lastPersonReading >= personReadingInterval, !isHandingOver, let frame = arView.session.currentFrame {
            lastPersonReading = clock
            reading = StagePersonFrameReader.worldTarget(from: frame)
            hasReading = true
        }
        #endif
        for (id, var item) in followers {
            item.hoverTime += dt
            item.follower.timeConstant = reduceMotion ? 0.4 : 0.18
            if hasReading {
                // The frame reader already applies the default world-space lift.
                let liftAdjustment = Self.followLift(for: item.kind) - StagePersonTracker.defaultLift
                item.follower.observe(reading.map { $0 + SIMD3(0, liftAdjustment, 0) }, at: clock)
            }
            let hover = SIMD3<Float>(0, StageEffectMath.hoverHeight(time: item.hoverTime, reduceMotion: reduceMotion), 0)
            let home = item.anchor.convert(position: hover, to: nil)
            let start = item.content.position(relativeTo: nil)
            let world = item.follower.advance(dt: dt, now: clock, home: home, start: start)
            item.content.position = item.anchor.convert(position: world, from: nil)
            if !reduceMotion && item.kind != .topHat {
                item.content.orientation = simd_quatf(angle: Float(item.hoverTime * 0.35), axis: [0, 1, 0])
            }
            placed[id] = item
        }
    }

    /// Where a worn accessory rests while no person is in view: a metre in front of the camera, upright.
    private func accessoryRestTransform() -> float4x4 {
        let camera = arView.cameraTransform
        let forward = camera.matrix.columns.2
        let flat = SIMD3<Float>(-forward.x, 0, -forward.z)
        let direction = simd_length(flat) > 0.1 ? simd_normalize(flat) : SIMD3<Float>(0, 0, -1)
        return Self.transform(at: camera.translation + direction, facing: camera.translation)
    }

    private static func followLift(for kind: ItemKind) -> Float {
        kind == .topHat || kind.isAccessory ? 0.02 : StagePersonTracker.defaultLift
    }

    private static func easeOutBack(_ t: Float) -> Float {
        let c1: Float = 1.6, c3 = c1 + 1
        let u = t - 1
        return 1 + c3 * u * u * u + c1 * u * u
    }

    // MARK: StageRendering

    var supportsFrontCamera: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        ARFaceTrackingConfiguration.isSupported && ARFaceTrackingConfiguration.supportsWorldTracking
        #endif
    }

    var backgroundsWorkOnFrontCamera: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        supportsFrontCamera && !Self.frontBackgroundSemantics.isEmpty
        #endif
    }

    func switchCamera(to camera: StageCamera) async throws(CameraSwitchError) {
        guard camera != activeCamera else { return }
        #if targetEnvironment(simulator)
        try? await Task.sleep(for: .milliseconds(600))
        activeCamera = camera
        store?.canPlace = camera == .back
        #else
        guard !isHandingOver, let arView,
              let initialFrame = arView.session.currentFrame, case .normal = initialFrame.camera.trackingState,
              let previousConfiguration = arView.session.configuration else { throw .notTracking }
        if camera == .front, !supportsFrontCamera { throw .unsupported }

        isHandingOver = true
        let waitClock = ContinuousClock()
        let waitStarted = waitClock.now
        await waitForSteadyCamera(until: waitStarted + .seconds(3))
        #if DEBUG
        let wait = waitStarted.duration(to: waitClock.now).components
        let waitSeconds = Double(wait.seconds) + Double(wait.attoseconds) / 1e18
        #endif
        guard !Task.isCancelled else {
            isHandingOver = false
            throw .timedOut
        }
        guard let frame = arView.session.currentFrame else {
            isHandingOver = false
            throw .notTracking
        }
        let oldCamera = frame.camera.transform
        let oldYaw = motionBridge.yaw()
        var oldTransforms: [UUID: simd_float4x4] = [:]
        for (id, entry) in placed where entry.mover == nil {
            oldTransforms[id] = entry.anchor.transformMatrix(relativeTo: nil)
        }

        lastHit = nil
        reticle?.isEnabled = false
        store?.canPlace = false
        coachingOverlay?.activatesAutomatically = false
        coachingOverlay?.setActive(false, animated: false)
        updateCameraDrawing()
        defer {
            // These anchors only hold screen-relative content, so they need a fresh origin in either world.
            reticle?.reanchor(.world(transform: matrix_identity_float4x4), preservingWorldTransform: false)
            for entry in placed.values where entry.mover != nil {
                entry.anchor.reanchor(.world(transform: matrix_identity_float4x4), preservingWorldTransform: false)
            }
            isHandingOver = false
            coachingOverlay?.activatesAutomatically = activeCamera == .back
            updateCameraDrawing()
        }

        let nextConfiguration = configuration(for: camera)
        let switchTimestamp = arView.session.currentFrame?.timestamp ?? frame.timestamp
        arView.session.run(nextConfiguration, options: [])
        let previousCamera = activeCamera
        let settled = await settledCameraTransform(after: switchTimestamp)
        let turn = Self.yawChange(from: oldYaw, to: settled?.yaw)
        #if DEBUG
        let motionLog = String(format: "turn=%.2f deg steadyWait=%.2f s", turn * 180 / .pi, waitSeconds)
        HandoverLog.append("--- \(Date()) \(previousCamera.rawValue) -> \(camera.rawValue): settled=\(settled != nil) objects=\(oldTransforms.count) \(motionLog)")
        #endif
        if let newCamera = settled?.transform,
           let map = StageCameraHandover.oldToNew(oldCamera, from: previousCamera, newCamera, to: camera, turnedBy: turn) {
            repinObjects(oldTransforms, using: map)
            activeCamera = camera
            #if DEBUG
            // Where each object now sits in the new camera's own frame: z below zero means in front of the lens.
            let view = simd_inverse(newCamera)
            for (id, old) in oldTransforms {
                let before = simd_inverse(oldCamera) * old.columns.3
                let after = view * (map * old).columns.3
                HandoverLog.append(String(format: "%@ old-camera xyz %.2f %.2f %.2f | new-camera xyz %.2f %.2f %.2f",
                                          String(id.uuidString.prefix(4)), before.x, before.y, before.z, after.x, after.y, after.z))
            }
            #endif
            return
        }

        let rollbackTimestamp = arView.session.currentFrame?.timestamp ?? frame.timestamp
        arView.session.run(previousConfiguration, options: [])
        // Finish recovery even if the caller stopped waiting after the session reset.
        let restoredCamera = await Task { @MainActor in
            await self.settledCameraTransform(after: rollbackTimestamp)
        }.value
        let rollbackTurn = Self.yawChange(from: oldYaw, to: restoredCamera?.yaw)
        guard let restoredCamera,
              let map = StageCameraHandover.oldToNew(
                  oldCamera, from: previousCamera, restoredCamera.transform, to: previousCamera, turnedBy: rollbackTurn
              ) else {
            // The old coordinates are no longer valid. Hide those objects until they are placed again.
            for id in oldTransforms.keys { placed[id]?.anchor.isEnabled = false }
            throw .stageLost
        }
        repinObjects(oldTransforms, using: map)
        throw .timedOut
        #endif
    }

    #if !targetEnvironment(simulator)
    private static let frontBackgroundSemantics: ARConfiguration.FrameSemantics = {
        if ARFaceTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            return .personSegmentationWithDepth
        }
        if ARFaceTrackingConfiguration.supportsFrameSemantics(.personSegmentation) {
            return .personSegmentation
        }
        return []
    }()

    private func configuration(for camera: StageCamera) -> ARConfiguration {
        if camera == .back { return worldTrackingConfiguration() }
        let config = ARFaceTrackingConfiguration()
        config.isWorldTrackingEnabled = true
        config.frameSemantics = Self.frontBackgroundSemantics
        return config
    }

    /// A rolling window catches movement even if the phone returns to its starting pose.
    private func waitForSteadyCamera(until deadline: ContinuousClock.Instant) async {
        let clock = ContinuousClock()
        let steadyDuration = 0.4
        let minimumRotationDot = cos(Float(1.5) * .pi / 360)
        var samples: [(timestamp: TimeInterval, position: SIMD4<Float>, rotation: simd_quatf)] = []

        while clock.now < deadline {
            if let frame = arView.session.currentFrame, case .normal = frame.camera.trackingState {
                let timestamp = frame.timestamp
                if let last = samples.last, timestamp - last.timestamp > 0.15 { samples.removeAll() }
                if timestamp > (samples.last?.timestamp ?? -.infinity) {
                    let transform = frame.camera.transform
                    let position = transform.columns.3
                    let rotation = simd_normalize(simd_quatf(transform))
                    while samples.count > 1, timestamp - samples[1].timestamp >= steadyDuration {
                        samples.removeFirst()
                    }
                    if let moved = samples.lastIndex(where: {
                        simd_distance(position, $0.position) >= 0.015
                            || abs(simd_dot(rotation.vector, $0.rotation.vector)) <= minimumRotationDot
                    }) {
                        samples.removeFirst(moved + 1)
                    }
                    samples.append((timestamp, position, rotation))
                    if let first = samples.first, timestamp - first.timestamp >= steadyDuration { return }
                }
            } else {
                samples.removeAll()
            }
            let nextPoll = min(clock.now + .milliseconds(50), deadline)
            guard (try? await clock.sleep(until: nextPoll)) != nil else { return }
        }
    }

    /// Use fresh frames so a stalled feed cannot count as steady tracking.
    private func settledCameraTransform(after timestamp: TimeInterval) async -> (transform: simd_float4x4, yaw: Double?)? {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(8)
        var lastTimestamp = timestamp
        var normalSince: TimeInterval?
        while clock.now < deadline {
            guard (try? await Task.sleep(for: .milliseconds(50))) != nil, clock.now < deadline else { break }
            guard let frame = arView.session.currentFrame else {
                normalSince = nil
                continue
            }
            guard frame.timestamp > lastTimestamp else { continue }
            if frame.timestamp - lastTimestamp > 0.15 { normalSince = nil }
            lastTimestamp = frame.timestamp
            guard case .normal = frame.camera.trackingState else {
                normalSince = nil
                continue
            }
            let start = normalSince ?? frame.timestamp
            normalSince = start
            if frame.timestamp - start >= 0.5 { return (frame.camera.transform, motionBridge.yaw()) }
        }
        return nil
    }

    /// Keep the turn continuous across the yaw wrap at half a revolution.
    private static func yawChange(from old: Double?, to new: Double?) -> Float {
        guard let old, let new else { return 0 }
        return Float((new - old).remainder(dividingBy: 2 * .pi))
    }

    /// Change the world target so RealityKit can anchor the existing entity in the new session.
    private func repinObjects(_ oldTransforms: [UUID: simd_float4x4], using map: simd_float4x4) {
        for (id, transform) in oldTransforms {
            placed[id]?.anchor.reanchor(.world(transform: map * transform), preservingWorldTransform: false)
        }
    }

    private func updateCameraDrawing() {
        // Gate the mover so background cues and fades can keep running without covering the performer.
        let drawBackgrounds = !isHandingOver && (activeCamera == .back || backgroundsWorkOnFrontCamera)
        for entry in placed.values { entry.mover?.isEnabled = drawBackgrounds }
        updateRoomOcclusion()
    }
    #endif

    func place(_ item: StageItem) -> Bool {
        guard activeCamera == .back else { return false }
        #if !targetEnvironment(simulator)
        guard !isHandingOver else { return false }
        #endif
        if item.kind.isBackdrop { return placeBackground(item) }
        // An accessory is worn, not placed: it needs no surface. Its resting spot (used only while no
        // person is in view) is a metre in front of the camera.
        let surface = item.kind.isAccessory ? (accessoryRestTransform(), false) : placementTransform(for: item.kind)
        guard let (transform, onWall) = surface else { return false }
        let anchor = AnchorEntity(world: transform)
        let content = Entity()
        content.addChild(StageItemBuilder.model(for: item.kind))
        content.generateCollisionShapes(recursive: true)
        anchor.addChild(content)

        let highlight = makeHighlight(for: item.kind, onWall: onWall)
        highlight.isEnabled = false
        anchor.addChild(highlight)
        anchor.name = item.id.uuidString

        arView.scene.addAnchor(anchor)
        placed[item.id] = Placed(anchor: anchor, content: content, highlight: highlight, kind: item.kind, effect: item.effect)
        applyState(item.id)
        return true
    }

    /// A virtual background needs no surface: it fills the whole frame behind the performer, like the
    /// background in a video call. ARKit's people occlusion draws people in front of it.
    private func placeBackground(_ item: StageItem) -> Bool {
        let anchor = AnchorEntity(world: .zero)
        let mover = Entity()
        let content = Entity()
        content.addChild(StageItemBuilder.model(for: item.kind))
        mover.addChild(content)
        anchor.addChild(mover)
        anchor.name = item.id.uuidString
        arView.scene.addAnchor(anchor)
        placed[item.id] = Placed(anchor: anchor, content: content, highlight: Entity(), kind: item.kind, effect: item.effect, mover: mover)
        applyState(item.id)
        return true
    }

    /// Put every showing background square to the screen at `backgroundDistance`, sized to cover the frame
    /// (aspect fill). Screen rays give the right answer in any orientation and with any lens.
    private func layoutBackgrounds() {
        guard placed.values.contains(where: { $0.mover != nil && $0.content.isEnabled }) else { return }
        let bounds = arView.bounds
        guard bounds.width > 0, bounds.height > 0,
              let centreRay = arView.ray(through: CGPoint(x: bounds.midX, y: bounds.midY)),
              let rightRay = arView.ray(through: CGPoint(x: bounds.maxX, y: bounds.midY)),
              let topRay = arView.ray(through: CGPoint(x: bounds.midX, y: bounds.minY)) else { return }
        let forward = simd_normalize(centreRay.direction)

        func point(_ origin: SIMD3<Float>, _ direction: SIMD3<Float>, _ depth: Float) -> SIMD3<Float>? {
            let along = simd_dot(direction, forward)
            return along > 1e-4 ? origin + direction * (depth / along) : nil
        }

        var layer: Float = 0
        for entry in placed.values {
            guard let mover = entry.mover, entry.content.isEnabled else { continue }
            let depth = backgroundDistance + layer * 0.05   // never two at exactly the same depth
            layer += 1
            guard let centre = point(centreRay.origin, centreRay.direction, depth),
                  let right = point(rightRay.origin, rightRay.direction, depth),
                  let top = point(topRay.origin, topRay.direction, depth) else { continue }
            let halfRight = right - centre, halfUp = top - centre
            let frameWidth = simd_length(halfRight) * 2 * backgroundOverscan
            var height = simd_length(halfUp) * 2 * backgroundOverscan
            guard frameWidth > 0, height > 0 else { continue }
            // Aspect fill: the image keeps its shape and covers the frame.
            if frameWidth / height > StageItemBuilder.backgroundAspect {
                height = frameWidth / StageItemBuilder.backgroundAspect
            }
            let x = simd_normalize(halfRight), y = simd_normalize(halfUp)
            let z = simd_normalize(simd_cross(x, y))   // towards the camera
            let matrix = float4x4(columns: (
                SIMD4<Float>(x * height, 0), SIMD4<Float>(y * height, 0), SIMD4<Float>(z * height, 0), SIMD4<Float>(centre, 1)
            ))
            mover.setTransformMatrix(matrix, relativeTo: nil)
        }
    }

    /// The room mesh (LiDAR) would hide a far-away background behind the nearest wall, so room occlusion
    /// is off while a background shows. People occlusion stays on throughout.
    private func updateRoomOcclusion() {
        let backgroundShowing = placed.values.contains { $0.mover != nil && $0.content.isEnabled }
        #if targetEnvironment(simulator)
        // The stand-in floor plays the part of the real room, which a background covers on a device.
        simulatorFloor?.isEnabled = !backgroundShowing
        #else
        guard ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) else { return }
        if backgroundShowing || isHandingOver || activeCamera == .front {
            arView.environment.sceneUnderstanding.options.remove(.occlusion)
        } else {
            arView.environment.sceneUnderstanding.options.insert(.occlusion)
        }
        #endif
    }

    func remove(_ id: UUID) {
        clearSparkles()
        tweens[id] = nil
        placed[id]?.anchor.removeFromParent()
        placed[id] = nil
        if selection == id { selection = nil }
        updateRoomOcclusion()
    }

    func setVisible(_ visible: Bool, for item: StageItem, animated: Bool) {
        guard var entry = placed[item.id] else { return }
        let wasVisible = entry.visible
        if !wasVisible || entry.effect != item.effect { entry.hoverTime = 0 }
        entry.effect = item.effect
        entry.visible = visible
        placed[item.id] = entry
        tweens[item.id] = nil
        guard animated, visible != wasVisible else {
            applyState(item.id)
            return
        }
        let content = entry.content
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let finish: () -> Void = { [weak self] in self?.applyState(item.id) }
        if entry.mover != nil {
            let curtainOffset = entry.kind == .curtain
                ? content.findEntity(named: "curtain-left").map { -$0.position.x - StageItemBuilder.backgroundAspect / 4 }
                : nil
            if reduceMotion, curtainOffset != nil { setCurtainOffset(0, on: content) }
            if visible {
                let wasEnabled = content.isEnabled
                content.isEnabled = true
                if !reduceMotion, let curtainOffset {
                    let from = wasEnabled ? curtainOffset : curtainTravel
                    setOpacity(1, on: content)
                    setCurtainOffset(from, on: content)
                    tweens[item.id] = Tween(kind: .curtainIn(from: from), duration: 0.7, completion: finish)
                } else {
                    setOpacity(0, on: content)
                    tweens[item.id] = Tween(kind: .fadeIn(from: 0), duration: 0.35, completion: finish)
                }
                updateRoomOcclusion()
                if !reduceMotion, entry.mover?.isEnabled == true { startStarShower(at: entry.anchor) }
            } else if !reduceMotion, let curtainOffset {
                setOpacity(1, on: content)
                tweens[item.id] = Tween(kind: .curtainOut(from: curtainOffset), duration: 0.7, completion: finish)
            } else {
                tweens[item.id] = Tween(kind: .fadeOut(to: 0), duration: 0.3, completion: finish)
            }
            return
        }
        if entry.effect == .flyIn && !reduceMotion {
            content.isEnabled = true
            content.scale = .one
            setOpacity(1, on: content)
            if visible {
                let from = flyStart(relativeTo: entry.anchor)
                let control = from * 0.5 + SIMD3<Float>(0, 0.8, 0)
                content.position = from
                content.orientation = simd_quatf(angle: StageEffectMath.flySpin(t: 0), axis: [0, 1, 0])
                tweens[item.id] = Tween(kind: .fly(from: from, control: control), duration: 0.9) { [weak self, anchor = entry.anchor] in
                    finish()
                    self?.startSparkle(at: anchor)
                }
            } else {
                content.position = .zero
                content.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
                tweens[item.id] = Tween(kind: .takeOff, duration: 0.8, completion: finish)
            }
            return
        }
        if visible {
            content.isEnabled = true
            if reduceMotion {
                let from: Float = mode == .setup ? ghostOpacity : 0
                content.scale = .one
                setOpacity(from, on: content)
                tweens[item.id] = Tween(kind: .fadeIn(from: from), duration: 0.3, completion: finish)
            } else {
                setOpacity(1, on: content)
                content.scale = SIMD3(repeating: 0.01)
                tweens[item.id] = Tween(kind: .scaleIn, duration: 0.35, completion: finish)
                if entry.effect == .appear || entry.effect == .float { startSparkle(at: entry.anchor) }
            }
        } else {
            if reduceMotion {
                let to: Float = mode == .setup ? ghostOpacity : 0
                tweens[item.id] = Tween(kind: .fadeOut(to: to), duration: 0.25, completion: finish)
            } else {
                tweens[item.id] = Tween(kind: .scaleOut, duration: 0.2, completion: finish)
            }
        }
    }

    /// Use the active camera's right so the approach comes from the right of the frame.
    private func flyStart(relativeTo anchor: AnchorEntity) -> SIMD3<Float> {
        let cameraRight = arView.cameraTransform.matrix.columns.0
        let horizontal = SIMD3<Float>(cameraRight.x, 0, cameraRight.z)
        let right = simd_length(horizontal) > 1e-4 ? simd_normalize(horizontal) : SIMD3<Float>(1, 0, 0)
        let worldStart = anchor.position(relativeTo: nil) + right * 1.4 + SIMD3<Float>(0, 1.2, 0)
        return anchor.convert(position: worldStart, from: nil)
    }

    func setMode(_ mode: StageMode) {
        self.mode = mode
        _ = container
        clearSparkles()
        tweens.removeAll()
        for id in placed.keys { applyState(id) }
        if mode == .perform { reticle?.isEnabled = false }
        updateHighlights()
    }

    func setSelection(_ id: UUID?) {
        selection = id
        updateHighlights()
    }

    // MARK: State

    private func startSparkle(at anchor: AnchorEntity) {
        guard !UIAccessibility.isReduceMotionEnabled, let sparkle = StageSparkle(at: .zero) else { return }
        anchor.addChild(sparkle.root)
        sparkles.append(sparkle)
    }

    private func startStarShower(at anchor: AnchorEntity) {
        guard let arView, let shower = StageSparkle.starShower() else { return }
        let camera = arView.cameraTransform
        let basis = camera.matrix.columns
        let back = SIMD3(basis.2.x, basis.2.y, basis.2.z)
        var up = SIMD3(basis.1.x, basis.1.y, basis.1.z)
        // Use screen up when available, including when the camera sensor is rotated relative to the screen.
        let bounds = arView.bounds
        if let topRay = arView.ray(through: CGPoint(x: bounds.midX, y: bounds.minY)) {
            let screenUp = topRay.direction - back * simd_dot(topRay.direction, back)
            if simd_length(screenUp) > 1e-4 { up = simd_normalize(screenUp) }
        }
        let right = simd_cross(up, back)
        let position = camera.translation - back * 2.5 + up * 1.2
        anchor.addChild(shower.root)
        shower.root.setTransformMatrix(float4x4(columns: (
            SIMD4(right, 0), SIMD4(up, 0), SIMD4(back, 0), SIMD4(position, 1)
        )), relativeTo: nil)
        sparkles.append(shower)
    }

    private func clearSparkles() {
        for sparkle in sparkles { sparkle.root.removeFromParent() }
        sparkles.removeAll()
    }

    /// The resting look of an item for the current mode and visibility.
    private func applyState(_ id: UUID) {
        guard let entry = placed[id] else { return }
        entry.content.scale = .one
        if entry.mover != nil {
            // A background has no ghost: hidden means not drawn, in setup as well as in a performance.
            entry.content.isEnabled = entry.visible
            if entry.kind == .curtain { setCurtainOffset(0, on: entry.content) }
            if entry.kind == .starfield {
                entry.content.children.first?.children.first?.position.x = 0
                placed[id]?.hoverTime = 0
            }
            setOpacity(1, on: entry.content)
            updateRoomOcclusion()
            return
        }
        entry.content.position = .zero
        entry.content.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        if !entry.visible { placed[id]?.hoverTime = 0 }
        placed[id]?.follower.reset()
        switch mode {
        case .setup:
            // An accessory has no ghost: there is no spot in the room to show it at.
            entry.content.isEnabled = entry.visible || !entry.kind.isAccessory
            setOpacity(entry.visible ? 1 : ghostOpacity, on: entry.content)
        case .perform:
            entry.content.isEnabled = entry.visible
            setOpacity(1, on: entry.content)
        }
    }

    private func setCurtainOffset(_ offset: Float, on content: Entity) {
        guard let left = content.findEntity(named: "curtain-left"),
              let right = content.findEntity(named: "curtain-right") else { return }
        let centre = StageItemBuilder.backgroundAspect / 4 + offset
        left.position.x = -centre
        right.position.x = centre
    }

    private func setOpacity(_ opacity: Float, on entity: Entity) {
        if opacity >= 0.999 {
            entity.components.remove(OpacityComponent.self)
        } else {
            entity.components.set(OpacityComponent(opacity: opacity))
        }
    }

    private func updateHighlights() {
        for (id, entry) in placed {
            entry.highlight.isEnabled = mode == .setup && id == selection
        }
    }

    private func makeHighlight(for kind: ItemKind, onWall: Bool) -> Entity {
        let material = UnlitMaterial(color: UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1))
        let radius = StageItemBuilder.footprint(for: kind)
        guard let mesh = StageItemBuilder.ringMesh(inner: radius - 0.012, outer: radius) else { return Entity() }
        let ring = ModelEntity(mesh: mesh, materials: [material])
        ring.position.y = 0.002
        return ring
    }

    // MARK: Placement

    /// World transform for a new item and whether it sits flush on a wall. Nil when there is no surface.
    private func placementTransform(for kind: ItemKind) -> (float4x4, Bool)? {
        #if targetEnvironment(simulator)
        // Centre first, then left, then right, so a single object sits in the middle of the frame.
        let column = objectSlot % 3, row = objectSlot / 3
        let x: Float = [0, -0.42, 0.42][column]
        let position: SIMD3<Float> = [x, 0, -0.3 - Float(row % 3) * 0.6]
        objectSlot += 1
        return (Self.transform(at: position, facing: cameraPosition), false)
        #else
        guard let hit = lastHit ?? raycastFromCentre() else { return nil }
        let m = hit.worldTransform
        let point = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        let camera = arView.cameraTransform.translation
        return (Self.transform(at: point, facing: camera), false)
        #endif
    }

    /// Upright at `position`, turned about Y only so its +Z front faces `target`.
    private static func transform(at position: SIMD3<Float>, facing target: SIMD3<Float>) -> float4x4 {
        let d = target - position
        let yaw = (abs(d.x) + abs(d.z)) < 1e-4 ? 0 : atan2(d.x, d.z)
        var transform = Transform(rotation: simd_quatf(angle: yaw, axis: [0, 1, 0]), translation: position)
        transform.scale = .one
        return transform.matrix
    }

    // MARK: Tap to select

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard mode == .setup, let store else { return }
        let point = gesture.location(in: arView)
        var entity = arView.entity(at: point)
        while let current = entity {
            if let id = UUID(uuidString: current.name), placed[id] != nil {
                store.selection = id
                return
            }
            entity = current.parent
        }
        store.selection = nil
    }
}
