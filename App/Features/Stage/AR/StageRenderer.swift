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
        /// Holds the model; scaled and faded by the Appear effect.
        let content: Entity
        let highlight: Entity
        let kind: ItemKind
        /// Backgrounds only: moved every frame so the image fills the frame, far behind everything else.
        var mover: Entity?
        var visible = false
    }

    private struct Tween {
        enum Kind { case scaleIn, scaleOut, fadeIn(from: Float), fadeOut(to: Float) }
        var kind: Kind
        var duration: Double
        var elapsed: Double = 0
        var completion: (() -> Void)?
    }

    private var placed: [UUID: Placed] = [:]
    private var tweens: [UUID: Tween] = [:]
    private var mode: StageMode = .setup
    private var selection: UUID?
    private var reticle: Entity?
    private var updates: (any Cancellable)?
    private let ghostOpacity: Float = 0.35
    /// How far away a virtual background is drawn, in metres: beyond the performer and every placed object,
    /// so people (ARKit people occlusion) and objects always appear in front of it.
    private let backgroundDistance: Float = 20
    /// The background is drawn a little larger than the frame, so its edge never shows while the phone moves.
    private let backgroundOverscan: Float = 1.15

    #if targetEnvironment(simulator)
    private var cameraPosition = SIMD3<Float>(0, 1.25, 2.7)
    private var objectSlot = 0
    private var simulatorFloor: Entity?
    #else
    private var lastHit: ARRaycastResult?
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
        store.canPlace = true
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
        startSession(in: view)
        buildReticle()
        #endif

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
        camera.look(at: [0, 0.45, -0.2], from: cameraPosition, relativeTo: nil)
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
    private func startSession(in view: UIView) {
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        config.environmentTexturing = .automatic
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
            arView.environment.sceneUnderstanding.options.insert(.occlusion)
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        arView.session.run(config)

        let coaching = ARCoachingOverlayView()
        coaching.session = arView.session
        coaching.goal = .anyPlane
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
        return arView.raycast(from: centre, allowing: .existingPlaneGeometry, alignment: .any).first
            ?? arView.raycast(from: centre, allowing: .estimatedPlane, alignment: .any).first
    }

    private func updateReticle() {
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

    private func tick(_ dt: Double) {
        #if !targetEnvironment(simulator)
        updateReticle()
        #endif
        layoutBackgrounds()
        for (id, var tween) in tweens {
            guard let item = placed[id] else { tweens[id] = nil; continue }
            tween.elapsed += dt
            let t = Float(min(1, tween.elapsed / tween.duration))
            switch tween.kind {
            case .scaleIn: item.content.scale = SIMD3(repeating: max(0.01, Self.easeOutBack(t)))
            case .scaleOut: item.content.scale = SIMD3(repeating: max(0.01, 1 - t * t))
            case let .fadeIn(from): setOpacity(from + (1 - from) * t, on: item.content)
            case let .fadeOut(to): setOpacity(1 + (to - 1) * t, on: item.content)
            }
            if t >= 1 {
                tweens[id] = nil
                tween.completion?()
            } else {
                tweens[id] = tween
            }
        }
    }

    private static func easeOutBack(_ t: Float) -> Float {
        let c1: Float = 1.6, c3 = c1 + 1
        let u = t - 1
        return 1 + c3 * u * u * u + c1 * u * u
    }

    // MARK: StageRendering

    func place(_ item: StageItem) -> Bool {
        if item.kind.isBackdrop { return placeBackground(item) }
        guard let (transform, onWall) = placementTransform(for: item.kind) else { return false }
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
        placed[item.id] = Placed(anchor: anchor, content: content, highlight: highlight, kind: item.kind)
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
        placed[item.id] = Placed(anchor: anchor, content: content, highlight: Entity(), kind: item.kind, mover: mover)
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
        if backgroundShowing {
            arView.environment.sceneUnderstanding.options.remove(.occlusion)
        } else {
            arView.environment.sceneUnderstanding.options.insert(.occlusion)
        }
        #endif
    }

    func remove(_ id: UUID) {
        tweens[id] = nil
        placed[id]?.anchor.removeFromParent()
        placed[id] = nil
        if selection == id { selection = nil }
        updateRoomOcclusion()
    }

    func setVisible(_ visible: Bool, for item: StageItem, animated: Bool) {
        guard placed[item.id] != nil else { return }
        let wasVisible = placed[item.id]!.visible
        placed[item.id]!.visible = visible
        tweens[item.id] = nil
        guard animated, visible != wasVisible, let entry = placed[item.id] else {
            applyState(item.id)
            return
        }
        let content = entry.content
        if entry.mover != nil {
            // A background fades: a full-frame image popping in at scale would look wrong.
            if visible {
                content.isEnabled = true
                setOpacity(0, on: content)
                tweens[item.id] = Tween(kind: .fadeIn(from: 0), duration: 0.35) { [weak self] in self?.applyState(item.id) }
                updateRoomOcclusion()
            } else {
                tweens[item.id] = Tween(kind: .fadeOut(to: 0), duration: 0.3) { [weak self] in self?.applyState(item.id) }
            }
            return
        }
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        if visible {
            content.isEnabled = true
            if reduceMotion {
                let from: Float = mode == .setup ? ghostOpacity : 0
                content.scale = .one
                setOpacity(from, on: content)
                tweens[item.id] = Tween(kind: .fadeIn(from: from), duration: 0.3) { [weak self] in self?.applyState(item.id) }
            } else {
                setOpacity(1, on: content)
                content.scale = SIMD3(repeating: 0.01)
                tweens[item.id] = Tween(kind: .scaleIn, duration: 0.35) { [weak self] in self?.applyState(item.id) }
            }
        } else {
            if reduceMotion {
                let to: Float = mode == .setup ? ghostOpacity : 0
                tweens[item.id] = Tween(kind: .fadeOut(to: to), duration: 0.25) { [weak self] in self?.applyState(item.id) }
            } else {
                tweens[item.id] = Tween(kind: .scaleOut, duration: 0.2) { [weak self] in self?.applyState(item.id) }
            }
        }
    }

    func setMode(_ mode: StageMode) {
        self.mode = mode
        _ = container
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

    /// The resting look of an item for the current mode and visibility.
    private func applyState(_ id: UUID) {
        guard let entry = placed[id] else { return }
        entry.content.scale = .one
        if entry.mover != nil {
            // A background has no ghost: hidden means not drawn, in setup as well as in a performance.
            entry.content.isEnabled = entry.visible
            setOpacity(1, on: entry.content)
            updateRoomOcclusion()
            return
        }
        switch mode {
        case .setup:
            entry.content.isEnabled = true
            setOpacity(entry.visible ? 1 : ghostOpacity, on: entry.content)
        case .perform:
            entry.content.isEnabled = entry.visible
            setOpacity(1, on: entry.content)
        }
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
        let column = objectSlot % 3, row = objectSlot / 3
        let position: SIMD3<Float> = [Float(column - 1) * 0.5, 0, 0.25 - Float(row % 3) * 0.55]
        objectSlot += 1
        return (Self.transform(at: position, facing: cameraPosition), false)
        #else
        guard let hit = lastHit ?? raycastFromCentre() else { return nil }
        let m = hit.worldTransform
        let point = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        let camera = arView.cameraTransform.translation
        let normal = SIMD3<Float>(m.columns.1.x, m.columns.1.y, m.columns.1.z)
        _ = normal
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
