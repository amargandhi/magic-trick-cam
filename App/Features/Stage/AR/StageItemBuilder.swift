//  StageItemBuilder.swift
//  Bundled props, code-built fallbacks and backdrop textures drawn as CGImages.
//  An object's origin is the point where it rests on the floor. A background is centred on its origin.
//  Models face +Z, so turning the anchor towards the camera turns the item's front to the camera.

import CoreGraphics
import RealityKit
import UIKit

enum StageItemBuilder {
    /// Width over height of every background image. The background model is this wide and 1 high, centred on
    /// its origin; the renderer scales it to fill the frame.
    static let backgroundAspect: Float = 1024.0 / 752.0

    private static var templates: [ItemKind: Entity] = [:]
    private static var hasStartedWarmUp = false

    /// Load templates once so placing an item never waits for a model.
    static func warmUp() async {
        guard !hasStartedWarmUp else { return }
        hasStartedWarmUp = true
        for kind in ItemKind.allCases {
            guard let name = kind.modelFile,
                  let url = Bundle.main.url(forResource: name, withExtension: "usdz"),
                  let template = try? await Entity(contentsOf: url) else { continue }
            templates[kind] = template
        }
    }

    static func model(for kind: ItemKind) -> Entity {
        if let template = templates[kind] { return template.clone(recursive: true) }
        return switch kind {
        case .rocket: rocket()
        case .topHat, .hatOnHead: topHat()
        case .rabbit: rabbit()
        case .starWand: starWand()
        case .crystalBall: crystalBall()
        case .playingCard: playingCard()
        case .giftBox: giftBox()
        case .balloon: balloon()
        case .tadaSign: tadaSign()
        case .curtain, .starfield, .spotlight, .studio: backdrop(kind)
        }
    }

    /// Radius of the selection ring under an object.
    static func footprint(for kind: ItemKind) -> Float {
        switch kind {
        case .rocket: 0.272
        case .topHat, .hatOnHead: 0.258
        case .rabbit: 0.165
        case .starWand: 0.255
        case .playingCard: 0.211
        case .crystalBall: 0.146
        case .giftBox: 0.24
        case .balloon: 0.2
        case .tadaSign: 0.3
        case .curtain, .starfield, .spotlight, .studio: 0.3
        }
    }

    // MARK: Objects

    private static func rocket() -> Entity {
        let root = Entity()
        let silver = pbr(UIColor(white: 0.8, alpha: 1), roughness: 0.3, metallic: 0.6)
        let red = pbr(UIColor(red: 0.72, green: 0.08, blue: 0.12, alpha: 1), roughness: 0.35)
        let body = ModelEntity(mesh: .generateCylinder(height: 0.36, radius: 0.11), materials: [silver])
        body.position.y = 0.18
        let nose = ModelEntity(mesh: .generateCone(height: 0.2, radius: 0.11), materials: [red])
        nose.position.y = 0.46
        root.addChild(body)
        root.addChild(nose)
        return root
    }

    private static func rabbit() -> Entity {
        let root = Entity()
        let fur = pbr(UIColor(white: 0.9, alpha: 1), roughness: 0.8)
        let body = ModelEntity(mesh: .generateSphere(radius: 0.12), materials: [fur])
        body.position.y = 0.12
        let head = ModelEntity(mesh: .generateSphere(radius: 0.085), materials: [fur])
        head.position = [0, 0.25, 0.06]
        root.addChild(body)
        root.addChild(head)
        for x: Float in [-0.045, 0.045] {
            let ear = ModelEntity(mesh: .generateSphere(radius: 0.075), materials: [fur])
            ear.scale = [0.3, 1, 0.22]
            ear.position = [x, 0.37, 0.055]
            root.addChild(ear)
        }
        return root
    }

    private static func starWand() -> Entity {
        let root = Entity()
        let lacquer = pbr(UIColor(white: 0.09, alpha: 1), roughness: 0.35)
        let gold = pbr(UIColor(red: 0.95, green: 0.78, blue: 0.25, alpha: 1), roughness: 0.3, metallic: 0.6)
        let handle = ModelEntity(mesh: .generateCylinder(height: 0.42, radius: 0.012), materials: [lacquer])
        handle.position.y = 0.21
        let tip = ModelEntity(mesh: .generateSphere(radius: 0.045), materials: [gold])
        tip.position.y = 0.455
        root.addChild(handle)
        root.addChild(tip)
        return root
    }

    private static func topHat() -> Entity {
        let root = Entity()
        let felt = pbr(UIColor(white: 0.06, alpha: 1), roughness: 0.7)
        let brim = ModelEntity(mesh: .generateCylinder(height: 0.014, radius: 0.2), materials: [felt])
        brim.position.y = 0.007
        let crown = ModelEntity(mesh: .generateCylinder(height: 0.24, radius: 0.12), materials: [felt])
        crown.position.y = 0.014 + 0.12
        let band = ModelEntity(
            mesh: .generateCylinder(height: 0.04, radius: 0.1215),
            materials: [pbr(UIColor(red: 0.62, green: 0.05, blue: 0.08, alpha: 1), roughness: 0.4)]
        )
        band.position.y = 0.014 + 0.035
        root.addChild(brim)
        root.addChild(crown)
        root.addChild(band)
        return root
    }

    private static func crystalBall() -> Entity {
        let root = Entity()
        let gold = pbr(UIColor(red: 0.85, green: 0.65, blue: 0.25, alpha: 1), roughness: 0.25, metallic: 1)
        let base = ModelEntity(mesh: .generateCylinder(height: 0.05, radius: 0.1), materials: [gold])
        base.position.y = 0.025
        let collar = ModelEntity(mesh: .generateCylinder(height: 0.025, radius: 0.075), materials: [gold])
        collar.position.y = 0.0625
        var glass = PhysicallyBasedMaterial()
        glass.baseColor = .init(tint: UIColor(red: 0.62, green: 0.48, blue: 1.0, alpha: 1))
        glass.roughness = 0.05
        glass.metallic = 0.1
        glass.clearcoat = .init(floatLiteral: 1)
        glass.emissiveColor = .init(color: UIColor(red: 0.35, green: 0.2, blue: 0.8, alpha: 1))
        glass.emissiveIntensity = 0.6
        glass.blending = .transparent(opacity: 0.82)
        let ball = ModelEntity(mesh: .generateSphere(radius: 0.13), materials: [glass])
        ball.position.y = 0.06 + 0.125
        root.addChild(base)
        root.addChild(collar)
        root.addChild(ball)
        return root
    }

    private static func playingCard() -> Entity {
        let root = Entity()
        let size = SIMD2<Float>(0.22, 0.31)
        let card = ModelEntity(
            mesh: .generateBox(width: size.x, height: size.y, depth: 0.006, cornerRadius: 0.002),
            materials: [pbr(.white, roughness: 0.5)]
        )
        card.position.y = size.y / 2
        root.addChild(card)
        if let face = texturedPlane(size, image: cardFace()) {
            face.position = [0, size.y / 2, 0.0035]
            root.addChild(face)
        }
        if let back = texturedPlane(size, image: cardBack()) {
            back.position = [0, size.y / 2, -0.0035]
            back.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
            root.addChild(back)
        }
        // A little forward lean, as if propped up.
        root.orientation = simd_quatf(angle: -0.12, axis: [1, 0, 0])
        return root
    }

    private static func giftBox() -> Entity {
        let root = Entity()
        let side: Float = 0.26
        let box = ModelEntity(
            mesh: .generateBox(size: side, cornerRadius: 0.006),
            materials: [pbr(UIColor(red: 0.12, green: 0.42, blue: 0.85, alpha: 1), roughness: 0.45)]
        )
        box.position.y = side / 2
        let ribbonMaterial = pbr(UIColor(red: 0.95, green: 0.78, blue: 0.25, alpha: 1), roughness: 0.3, metallic: 0.6)
        let ribbonA = ModelEntity(mesh: .generateBox(width: side + 0.006, height: side + 0.006, depth: 0.04), materials: [ribbonMaterial])
        ribbonA.position.y = side / 2
        let ribbonB = ModelEntity(mesh: .generateBox(width: 0.04, height: side + 0.006, depth: side + 0.006), materials: [ribbonMaterial])
        ribbonB.position.y = side / 2
        root.addChild(box)
        root.addChild(ribbonA)
        root.addChild(ribbonB)
        for sign: Float in [-1, 1] {
            let loop = ModelEntity(mesh: .generateSphere(radius: 0.04), materials: [ribbonMaterial])
            loop.scale = [1.3, 0.7, 0.6]
            loop.position = [sign * 0.045, side + 0.025, 0]
            loop.orientation = simd_quatf(angle: sign * 0.5, axis: [0, 0, 1])
            root.addChild(loop)
        }
        return root
    }

    private static func balloon() -> Entity {
        let root = Entity()
        let red = pbr(UIColor(red: 0.9, green: 0.1, blue: 0.2, alpha: 1), roughness: 0.15)
        let string = ModelEntity(mesh: .generateCylinder(height: 0.42, radius: 0.0025), materials: [pbr(.white, roughness: 0.8)])
        string.position.y = 0.21
        let knot = ModelEntity(mesh: .generateCone(height: 0.03, radius: 0.015), materials: [red])
        knot.position.y = 0.435
        let body = ModelEntity(mesh: .generateSphere(radius: 0.14), materials: [red])
        body.scale = [1, 1.18, 1]
        body.position.y = 0.45 + 0.14 * 1.18
        let weight = ModelEntity(
            mesh: .generateBox(width: 0.06, height: 0.03, depth: 0.06, cornerRadius: 0.008),
            materials: [pbr(UIColor(white: 0.85, alpha: 1), roughness: 0.3, metallic: 0.8)]
        )
        weight.position.y = 0.015
        root.addChild(weight)
        root.addChild(string)
        root.addChild(knot)
        root.addChild(body)
        return root
    }

    private static func tadaSign() -> Entity {
        let root = Entity()
        let mesh = MeshResource.generateText(
            "Ta-da!",
            extrusionDepth: 0.03,
            font: .systemFont(ofSize: 0.12, weight: .heavy),
            containerFrame: .zero,
            alignment: .center,
            lineBreakMode: .byWordWrapping
        )
        let gold = pbr(UIColor(red: 1.0, green: 0.78, blue: 0.2, alpha: 1), roughness: 0.2, metallic: 1)
        let text = ModelEntity(mesh: mesh, materials: [gold])
        let bounds = mesh.bounds
        let plinthHeight: Float = 0.03
        text.position = [-bounds.center.x, plinthHeight - bounds.min.y, -bounds.center.z]
        let plinth = ModelEntity(
            mesh: .generateBox(width: bounds.extents.x + 0.06, height: plinthHeight, depth: 0.08, cornerRadius: 0.006),
            materials: [pbr(UIColor(red: 0.45, green: 0.06, blue: 0.12, alpha: 1), roughness: 0.5)]
        )
        plinth.position.y = plinthHeight / 2
        root.addChild(plinth)
        root.addChild(text)
        return root
    }

    // MARK: Backdrops

    private static func backdrop(_ kind: ItemKind) -> Entity {
        let root = Entity()
        let image: CGImage? = switch kind {
        case .curtain: curtainImage()
        case .starfield: starfieldImage()
        case .spotlight: spotlightImage()
        default: studioImage()
        }
        if kind == .curtain, let image {
            let halfPixels = image.width / 2
            let size = SIMD2<Float>(backgroundAspect / 2, 1)
            let leftImage = image.cropping(to: CGRect(x: 0, y: 0, width: halfPixels, height: image.height))
            let rightImage = image.cropping(to: CGRect(x: halfPixels, y: 0, width: halfPixels, height: image.height))
            if let left = texturedPlane(size, image: leftImage, lit: false),
               let right = texturedPlane(size, image: rightImage, lit: false) {
                left.name = "curtain-left"
                right.name = "curtain-right"
                left.position.x = -size.x / 2
                right.position.x = size.x / 2
                root.addChild(left)
                root.addChild(right)
                return root
            }
        }
        if let panel = texturedPlane([backgroundAspect, 1], image: image, lit: false) {
            root.addChild(panel)
        }
        return root
    }

    // MARK: Helpers

    static func pbr(_ color: UIColor, roughness: Float, metallic: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        return material
    }

    /// A plane in XY facing +Z, painted with `image`. Unlit for backdrops so room lighting never dims them.
    private static func texturedPlane(_ size: SIMD2<Float>, image: CGImage?, lit: Bool = true) -> ModelEntity? {
        guard let image, let texture = try? TextureResource(image: image, options: .init(semantic: .color)) else { return nil }
        let mesh = MeshResource.generatePlane(width: size.x, height: size.y)
        if lit {
            var material = PhysicallyBasedMaterial()
            material.baseColor = .init(tint: .white, texture: .init(texture))
            material.roughness = 0.5
            return ModelEntity(mesh: mesh, materials: [material])
        } else {
            var material = UnlitMaterial()
            material.color = .init(tint: .white, texture: .init(texture))
            return ModelEntity(mesh: mesh, materials: [material])
        }
    }

    /// A flat ring in the XZ plane, visible from both sides.
    static func ringMesh(inner: Float, outer: Float, segments: Int = 72) -> MeshResource? {
        var positions: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for i in 0..<segments {
            let angle = Float(i) / Float(segments) * 2 * .pi
            positions.append([cos(angle) * outer, 0, sin(angle) * outer])
            positions.append([cos(angle) * inner, 0, sin(angle) * inner])
        }
        for i in 0..<segments {
            let o0 = UInt32(2 * i), i0 = o0 + 1
            let o1 = UInt32(2 * ((i + 1) % segments)), i1 = o1 + 1
            indices += [o0, i0, o1, i0, i1, o1]
            indices += [o0, o1, i0, i0, o1, i1]
        }
        var descriptor = MeshDescriptor(name: "ring")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.primitives = .triangles(indices)
        return try? MeshResource.generate(from: [descriptor])
    }

    // MARK: Textures

    private static func drawImage(width: Int, height: Int, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        draw(context)
        return context.makeImage()
    }

    private static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    private static func verticalGradient(_ context: CGContext, top: CGColor, bottom: CGColor, height: Int, width: Int) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [bottom, top] as CFArray, locations: [0, 1]) else { return }
        // CG origin is bottom-left.
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        _ = width
    }

    /// Deep red velvet with vertical folds, a pelmet on top and a gold fringe.
    private static func curtainImage() -> CGImage? {
        let w = 1024, h = 752
        return drawImage(width: w, height: h) { c in
            for x in 0..<w {
                let t = Double(x) / Double(w)
                let fold = 0.5 + 0.5 * sin(t * .pi * 2 * 14) * 0.85 + 0.15 * sin(t * .pi * 2 * 37)
                let shade = 0.25 + 0.75 * max(0, min(1, fold))
                c.setFillColor(color(0.55 * shade + 0.04, 0.03 * shade, 0.06 * shade))
                c.fill(CGRect(x: x, y: 0, width: 1, height: h))
            }
            // Darken toward the floor and the top.
            if let shadow = CGGradient(colorsSpace: nil, colors: [color(0, 0, 0, 0.45), color(0, 0, 0, 0)] as CFArray, locations: [0, 1]) {
                c.drawLinearGradient(shadow, start: .zero, end: CGPoint(x: 0, y: h / 3), options: [])
            }
            // Pelmet.
            let pelmet = CGRect(x: 0, y: h - 110, width: w, height: 110)
            c.setFillColor(color(0.42, 0.02, 0.05))
            c.fill(pelmet)
            for i in 0..<12 {
                let x = CGFloat(i) * CGFloat(w) / 12
                c.setFillColor(color(0.32, 0.01, 0.04))
                c.fillEllipse(in: CGRect(x: x, y: CGFloat(h) - 150, width: CGFloat(w) / 12, height: 80))
            }
            c.setFillColor(color(0.9, 0.7, 0.25))
            c.fill(CGRect(x: 0, y: h - 116, width: w, height: 8))
        }
    }

    /// Dark night sky with a few hundred stars and a faint glow at the horizon.
    private static func starfieldImage() -> CGImage? {
        // Twice the other backgrounds: it fills a tall phone screen, and stars must stay sharp when enlarged.
        let w = 2048, h = 1504
        return drawImage(width: w, height: h) { c in
            verticalGradient(c, top: color(0.01, 0.01, 0.06), bottom: color(0.06, 0.08, 0.22), height: h, width: w)
            var seed: UInt64 = 0x5EED
            func next() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 11) / Double(1 << 53)
            }
            for _ in 0..<1100 {
                let x = next() * Double(w), y = next() * Double(h)
                let r = 0.6 + pow(next(), 4) * 3.2
                let b = 0.55 + next() * 0.45
                c.setFillColor(color(b, b, min(1, b + 0.1)))
                c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
            // A couple of bright stars with a soft halo.
            for _ in 0..<14 {
                let x = next() * Double(w), y = Double(h) * (0.35 + next() * 0.6)
                c.setFillColor(color(0.8, 0.85, 1, 0.12))
                c.fillEllipse(in: CGRect(x: x - 18, y: y - 18, width: 36, height: 36))
                c.setFillColor(color(1, 1, 1))
                c.fillEllipse(in: CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
            }
        }
    }

    /// Near-black stage with a soft cone of light and a pool on the floor.
    private static func spotlightImage() -> CGImage? {
        let w = 1024, h = 752
        return drawImage(width: w, height: h) { c in
            c.setFillColor(color(0.03, 0.03, 0.04))
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // Cone from the top centre.
            c.saveGState()
            let cone = CGMutablePath()
            cone.move(to: CGPoint(x: Double(w) * 0.46, y: Double(h)))
            cone.addLine(to: CGPoint(x: Double(w) * 0.54, y: Double(h)))
            cone.addLine(to: CGPoint(x: Double(w) * 0.78, y: 90))
            cone.addLine(to: CGPoint(x: Double(w) * 0.22, y: 90))
            cone.closeSubpath()
            c.addPath(cone)
            c.clip()
            if let beam = CGGradient(colorsSpace: nil, colors: [color(1, 0.95, 0.8, 0.22), color(1, 0.95, 0.8, 0.04)] as CFArray, locations: [0, 1]) {
                c.drawLinearGradient(beam, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 90), options: [])
            }
            c.restoreGState()
            // Pool of light.
            c.saveGState()
            c.translateBy(x: CGFloat(w) / 2, y: 95)
            c.scaleBy(x: 3.2, y: 1)
            if let pool = CGGradient(colorsSpace: nil, colors: [color(1, 0.96, 0.85, 0.9), color(1, 0.9, 0.7, 0.25), color(1, 0.9, 0.7, 0)] as CFArray, locations: [0, 0.45, 1]) {
                c.drawRadialGradient(pool, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 95, options: [])
            }
            c.restoreGState()
        }
    }

    /// Plain soft studio wall: light grey fading down, with a gentle vignette.
    private static func studioImage() -> CGImage? {
        let w = 1024, h = 752
        return drawImage(width: w, height: h) { c in
            verticalGradient(c, top: color(0.86, 0.86, 0.88), bottom: color(0.62, 0.63, 0.66), height: h, width: w)
            if let vignette = CGGradient(colorsSpace: nil, colors: [color(1, 1, 1, 0.18), color(0, 0, 0, 0.18)] as CFArray, locations: [0, 1]) {
                let centre = CGPoint(x: w / 2, y: h / 2)
                c.drawRadialGradient(vignette, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: CGFloat(w) * 0.7, options: [.drawsAfterEndLocation])
            }
        }
    }

    /// Ace of hearts.
    private static func cardFace() -> CGImage? {
        let w = 440, h = 620
        return drawImage(width: w, height: h) { c in
            c.setFillColor(color(0.98, 0.98, 0.96))
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            c.setStrokeColor(color(0.8, 0.8, 0.8))
            c.setLineWidth(6)
            c.stroke(CGRect(x: 14, y: 14, width: w - 28, height: h - 28))
            let red = color(0.8, 0.06, 0.12)
            heart(c, centre: CGPoint(x: w / 2, y: h / 2), size: 200, color: red)
            heart(c, centre: CGPoint(x: 60, y: h - 130), size: 50, color: red)
            heart(c, centre: CGPoint(x: w - 60, y: 130), size: 50, color: red)
            // "A" in the corners, drawn as strokes so no text layout is needed.
            c.setStrokeColor(red)
            c.setLineWidth(9)
            c.setLineCap(.round)
            for (x, y, flip) in [(60.0, Double(h) - 60, 1.0), (Double(w) - 60, 60.0, -1.0)] {
                c.move(to: CGPoint(x: x - 22 * flip, y: y - 30 * flip))
                c.addLine(to: CGPoint(x: x, y: y + 30 * flip))
                c.addLine(to: CGPoint(x: x + 22 * flip, y: y - 30 * flip))
                c.move(to: CGPoint(x: x - 12 * flip, y: y - 8 * flip))
                c.addLine(to: CGPoint(x: x + 12 * flip, y: y - 8 * flip))
                c.strokePath()
            }
        }
    }

    private static func cardBack() -> CGImage? {
        let w = 440, h = 620
        return drawImage(width: w, height: h) { c in
            c.setFillColor(color(0.98, 0.98, 0.96))
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            c.setFillColor(color(0.6, 0.05, 0.1))
            c.fill(CGRect(x: 24, y: 24, width: w - 48, height: h - 48))
            c.setStrokeColor(color(1, 1, 1, 0.35))
            c.setLineWidth(3)
            var d = -h
            while d < w {
                c.move(to: CGPoint(x: d, y: 0)); c.addLine(to: CGPoint(x: d + h, y: h))
                c.move(to: CGPoint(x: d + h, y: 0)); c.addLine(to: CGPoint(x: d, y: h))
                d += 28
            }
            c.strokePath()
        }
    }

    private static func heart(_ c: CGContext, centre: CGPoint, size: CGFloat, color: CGColor) {
        let s = size / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: centre.x, y: centre.y - s))
        path.addCurve(to: CGPoint(x: centre.x - s, y: centre.y + s * 0.35),
                      control1: CGPoint(x: centre.x - s * 0.3, y: centre.y - s * 0.55),
                      control2: CGPoint(x: centre.x - s, y: centre.y - s * 0.2))
        path.addArc(center: CGPoint(x: centre.x - s * 0.5, y: centre.y + s * 0.4), radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addArc(center: CGPoint(x: centre.x + s * 0.5, y: centre.y + s * 0.4), radius: s * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addCurve(to: CGPoint(x: centre.x, y: centre.y - s),
                      control1: CGPoint(x: centre.x + s, y: centre.y - s * 0.2),
                      control2: CGPoint(x: centre.x + s * 0.3, y: centre.y - s * 0.55))
        c.addPath(path)
        c.setFillColor(color)
        c.fillPath()
    }
}
