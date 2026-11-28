import RealityKit
import UIKit

@MainActor
struct StageSparkle {
    private static let starFlare = loadTexture("StarFlare")
    private static let lightRing = loadTexture("LightRing")

    let root: Entity
    let lifetime: Double
    private let ring: ModelEntity?
    private(set) var age: Double = 0

    init?(at position: SIMD3<Float>) {
        guard let starFlare = Self.starFlare, let lightRing = Self.lightRing else { return nil }

        var burst = ParticleEmitterComponent()
        burst.emitterShape = .point
        burst.emissionDirection = [0, 1, 0]
        burst.speed = 0.48
        burst.speedVariation = 0.12
        burst.timing = .once(emit: .init(duration: 0.3))
        burst.mainEmitter.birthRate = 200
        burst.mainEmitter.lifeSpan = 0.7
        burst.mainEmitter.spreadingAngle = .pi / 3
        burst.mainEmitter.size = 0.035
        burst.mainEmitter.sizeVariation = 0.015
        burst.mainEmitter.image = starFlare
        burst.mainEmitter.blendMode = .additive
        burst.mainEmitter.opacityCurve = .linearFadeOut
        burst.mainEmitter.color = .evolving(
            start: .single(UIColor(red: 1, green: 0.88, blue: 0.62, alpha: 1)),
            end: .single(.white)
        )

        var material = UnlitMaterial()
        material.color = .init(texture: .init(lightRing))
        material.blending = .transparent(opacity: .init(scale: 1))
        let ring = ModelEntity(mesh: .generatePlane(width: 1, depth: 1), materials: [material])
        ring.position.y = 0.003
        ring.scale = SIMD3(repeating: 0.1)

        let root = Entity()
        root.position = position
        root.components.set(burst)
        root.addChild(ring)
        self.root = root
        self.ring = ring
        lifetime = 1.5
    }

    private init(showerRoot: Entity) {
        root = showerRoot
        ring = nil
        lifetime = 3
    }

    static func starShower() -> StageSparkle? {
        guard let starFlare else { return nil }

        var shower = ParticleEmitterComponent()
        shower.emitterShape = .box
        shower.emitterShapeSize = [3, 0.05, 0.1]
        shower.birthLocation = .volume
        shower.birthDirection = .local
        shower.emissionDirection = [0, -1, 0]
        shower.speed = 1.1
        shower.speedVariation = 0.2
        shower.timing = .once(emit: .init(duration: 1.5))
        shower.mainEmitter.birthRate = 100
        shower.mainEmitter.lifeSpan = 1.5
        shower.mainEmitter.spreadingAngle = .pi / 18
        shower.mainEmitter.size = 0.025
        shower.mainEmitter.sizeVariation = 0.012
        shower.mainEmitter.image = starFlare
        shower.mainEmitter.blendMode = .additive
        shower.mainEmitter.opacityCurve = .linearFadeOut
        shower.mainEmitter.color = .evolving(
            start: .single(UIColor(red: 1, green: 0.91, blue: 0.69, alpha: 1)),
            end: .single(.white)
        )

        let root = Entity()
        root.components.set(shower)
        return StageSparkle(showerRoot: root)
    }

    mutating func advance(by dt: Double) {
        age += dt
        guard let ring, ring.isEnabled else { return }
        let progress = Float(min(1, age / 0.5))
        ring.scale = SIMD3(repeating: 0.1 + 0.8 * progress)
        ring.components.set(OpacityComponent(opacity: 1 - progress))
        ring.isEnabled = progress < 1
    }

    private static func loadTexture(_ name: String) -> TextureResource? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
        return try? TextureResource.load(contentsOf: url)
    }
}
