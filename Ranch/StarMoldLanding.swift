import SceneKit
import simd

@MainActor
final class StarMoldLanding {
    let point: TrailPoint
    let stage: SCNNode

    private let scene: SCNScene
    private let ranchBackground: Any?
    private let spaceBackground: UIImage?
    private let reduced: Bool
    private let star: SCNNode
    private let wake: [SCNNode]
    private let rings: [SCNNode]
    private let sparks: [(node: SCNNode, direction: SIMD3<Float>, size: Float)]
    private var elapsed: Float = 0
    private static let descent: Float = 1.65
    private static let touchdown: Float = 3.75
    private static let end: Float = 5.65

    init(point: TrailPoint, height: Float, scene: SCNScene, art: RanchArt, reduced: Bool) {
        let stage = SCNNode()
        self.stage = stage
        self.point = point
        self.scene = scene
        self.reduced = reduced
        ranchBackground = scene.background.contents
        var random = TrailRandom(state: 424213)
        spaceBackground = reduced ? nil : SpaceArt.starfield([0x090916,0x1B1A3B,0x3E294B], rng: &random)

        star = art.mold(.star)
        wake = (0..<(reduced ? 0 : 17)).map { index in
            art.oval(stage,index.isMultiple(of:3) ? 0xFFF7BA : 0xF6A464,0,0,0,0.42,0.42,0.42,glow:true)
        }
        rings = (0..<(reduced ? 1 : 2)).map { index in
            art.hoop(stage,index == 0 ? 0xFFE5A1 : 0xF9AA71,0.60,0.033,0,0.10,0,glow:true)
        }
        sparks = (0..<(reduced ? 7 : 23)).map { index in
            let angle = Float(index) * 2.39996
            let speed = Float.random(in: 1.1...4.3, using: &random)
            let direction = SIMD3<Float>(cos(angle)*speed,Float.random(in: 0.8...3.5,using:&random),sin(angle)*speed)
            let size = Float.random(in: 0.046...0.14, using: &random)
            let node = art.oval(stage,index.isMultiple(of:3) ? 0xFFF8D7 : 0xFFCA73,0,0,0,size,size,size,glow:true)
            return (node, direction, size)
        }
        stage.simdPosition = PlanetSurface.point(point, height + 0.04)
        stage.simdOrientation = PlanetSurface.frame(point)
        stage.addChildNode(star)
        let key = SCNNode()
        let light = SCNLight()
        light.type = .omni
        light.color = pigment(0xFFF1CF)
        light.intensity = 355
        light.categoryBitMask = 8
        key.light = light
        key.position = .init(1.6, 2.0, 3.2)
        star.enumerateChildNodes { node, _ in node.categoryBitMask = 8 }
        star.addChildNode(key)
        for ring in rings { ring.isHidden = true; ring.castsShadow = false }
        for spark in sparks { spark.node.isHidden = true; spark.node.castsShadow = false }
        for plume in wake { plume.castsShadow = false }
    }

    func advance(_ delta: Float, camera: SCNNode, sky: SCNNode) -> Bool {
        if elapsed == 0 {
            RanchSound.shared.play(reduced ? .boop : .lore)
            if let spaceBackground {
                scene.background.contents = spaceBackground
                sky.isHidden = true
            }
        }
        let previous = elapsed
        elapsed += delta
        if reduced {
            settle(at: min(0.48, elapsed), camera: camera)
            return elapsed >= 1.2
        }
        if elapsed < Self.descent {
            let t = elapsed / Self.descent
            let position = orbitPath(t)
            star.simdPosition = position
            star.simdScale = .init(repeating: 2.9)
            star.eulerAngles = .init(-0.25,0.4-t*0.7,-0.42+t*0.65)
            streak(progress: t, width: 3.1, along: orbitPath)
            aim(camera, from: mix([6,53,86], [3,47,73], t), at: mix([-6,27,0], [1,24,0], t))
            return false
        }
        if previous < Self.descent { restoreSky(sky) }
        if elapsed < Self.touchdown {
            let t = (elapsed - Self.descent) / (Self.touchdown - Self.descent)
            let frame = t*t*(3-2*t)
            star.simdPosition = descentPath(t)
            star.simdScale = .init(repeating: 1.60 - 0.60 * frame)
            star.eulerAngles = .init(-0.25*(1-t),0.08+0.33*t,-0.46*(1-t))
            streak(progress: t, width: 1.28, along: descentPath)
            aim(camera, from: mix([8,12.5,26], [3.1,2.85,7.3], frame), at: mix([-1.5,10.6,-1], [0,1.05,0], frame))
            return false
        }
        if previous < Self.touchdown {
            for plume in wake { plume.isHidden = true }
            RanchSound.shared.play(.boop)
        }
        settle(at: elapsed - Self.touchdown, camera: camera)
        return elapsed >= Self.end
    }

    func finish(sky: SCNNode) {
        restoreSky(sky)
        stage.removeFromParentNode()
    }

    private func restoreSky(_ sky: SCNNode) {
        scene.background.contents = ranchBackground
        sky.isHidden = false
    }

    private func orbitPath(_ t: Float) -> SIMD3<Float> {
        mix([-24,62,-22], [4,30,-1], t) + [0,6*sin(t * .pi),0]
    }

    private func descentPath(_ t: Float) -> SIMD3<Float> {
        mix([-7,18,-5], .zero, pow(t,1.45)) + [0,1.4*sin(t * .pi),0]
    }

    private func streak(progress: Float, width: Float, along path: (Float) -> SIMD3<Float>) {
        for (i, plume) in wake.enumerated() {
            let fraction = Float(i) / Float(wake.count)
            let sample = progress - 0.07 - 0.32*fraction
            plume.isHidden = sample < 0
            let position = path(max(0,sample))
            plume.simdPosition = position + [sin(Float(i)*2.4)*fraction*width*0.30,0.30*width,cos(Float(i)*2.4)*fraction*width*0.30]
            let tangent = path(max(0,sample)+0.016) - position
            plume.simdOrientation = simd_quatf(from: [0,1,0], to: simd_normalize(tangent))
            let scale = width * (0.28 - 0.20*fraction)
            plume.simdScale = [scale,1.75*scale,scale]
            plume.opacity = CGFloat(0.94 * (1-fraction))
        }
    }

    private func settle(at time: Float, camera: SCNNode) {
        let hop = min(1, time / 0.67)
        let squeeze = reduced ? 0 : 0.21 * max(0, 1 - time / 0.16)
        star.simdPosition = [0,reduced ? 0 : 0.55*sin(hop * .pi),0]
        star.simdScale = [1 + squeeze,1 - squeeze,1 + squeeze]
        star.eulerAngles = .init(0,0.40,reduced ? 0 : 0.14*sin(hop * 2 * .pi)*(1-hop))
        let drift = reduced ? 0 : min(1, time / 1.7)
        aim(camera, from: mix([3.1,2.85,7.3], [2.2,2.65,6.5], drift), at: [0,1.05,0])

        for (i, ring) in rings.enumerated() {
            let t = min(1,max(0,(time-Float(i)*0.13)/0.58))
            ring.isHidden = t == 0 || t == 1
            ring.simdScale = [1+5*t,1,1+5*t]
            ring.opacity = CGFloat((1-t)*0.80)
        }
        let spread = min(1,time/0.94)
        for (node, direction, size) in sparks {
            node.isHidden = spread >= 1
            node.opacity = CGFloat(1-spread)
            let p = direction * spread * (reduced ? 0.39 : 1)
            node.simdPosition = [p.x,0.12+p.y*(1.35-spread),p.z]
            node.simdScale = .init(repeating: size * (1 - 0.7 * spread))
        }
    }

    private func aim(_ camera: SCNNode, from eye: SIMD3<Float>, at target: SIMD3<Float>) {
        camera.simdPosition = stage.simdConvertPosition(eye, to: nil)
        camera.simdLook(at: stage.simdConvertPosition(target, to: nil),
                        up: stage.simdOrientation.act([0,1,0]), localFront: [0,0,-1])
    }

    private func mix(_ start: SIMD3<Float>, _ end: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        start + (end - start) * t
    }
}
