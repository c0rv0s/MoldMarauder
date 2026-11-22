import SceneKit
import UIKit
import simd

@MainActor
final class CrystalPrison {
    let root = SCNNode()
    let shell = SCNNode()
    let captive: SCNNode
    private let aura: SCNNode
    private let art: RanchArt
    private let height: Float

    init(_ kind: MoldKind, height: Float, art: RanchArt, model: SCNNode? = nil) {
        self.art = art
        self.height = height
        let size = height / 3.5
        captive = model ?? art.mold(kind)
        captive.simdScale = .init(repeating: size * 0.75)
        captive.position.y = height * 0.20
        root.addChildNode(captive)
        root.addChildNode(shell)
        art.crystal(shell, 0xB67CFB, 0, 0, 0, height, width: 1.65)
        let glass = SCNMaterial()
        glass.diffuse.contents = pigment(0xB58AFB)
        glass.emission.contents = pigment(0xB178FF)
        glass.emission.intensity = 0.14
        glass.specular.contents = pigment(0xF5E4FF)
        glass.shininess = 0.8
        glass.transparency = 0.30
        glass.blendMode = .alpha
        glass.writesToDepthBuffer = false
        if let prism = shell.childNodes.first {
            prism.geometry?.firstMaterial = glass
            prism.renderingOrder = 4
            prism.castsShadow = false
        }
        for i in 0..<4 {
            let angle = Float(i) * 1.57 + 0.5
            art.crystal(shell, i.isMultiple(of: 2) ? 0x572A8D : 0x9569D1,
                        cos(angle) * size * 0.95, 0, sin(angle) * size * 0.95,
                        size * (0.69 + Float(i % 3) * 0.24), lean: 0.26 * cos(angle))
        }
        let base = SCNCylinder(radius: CGFloat(size * 1.12), height: CGFloat(size * 0.13))
        base.radialSegmentCount = 8
        art.node(base, 0x342359, on: root)
        aura = art.hoop(root, 0xBD83FE, CGFloat(size * 1.24), CGFloat(size * 0.04), 0, size * 0.11, 0, glow: true)
        aura.opacity = 0.35
    }

    func glow(_ strength: Float) {
        shell.childNodes.first?.geometry?.firstMaterial?.emission.intensity = CGFloat(0.14 + 3.1 * strength)
        aura.opacity = CGFloat(0.35 + 0.65 * strength)
        aura.simdScale = .init(repeating: 1 + strength * 0.17)
    }

    func shatter(reduced: Bool) {
        shell.isHidden = true
        let ring = art.hoop(root, 0xEAC9FF, CGFloat(height * 0.30), 0.045, 0, height * 0.32, 0, glow: true)
        ring.castsShadow = false
        ring.runAction(.sequence([
            .group([.scale(to: reduced ? 1 : 3.8, duration: 0.75), .fadeOut(duration: 0.73)]),
            .removeFromParentNode()
        ]))
        guard !reduced else { return }
        let debris = SCNNode()
        root.addChildNode(debris)
        for i in 0..<24 {
            let angle = Float(i) * 2.39996
            let reach = height * (0.42 + Float(i % 5) * 0.18)
            let shard = SCNNode()
            shard.position.y = height * (0.20 + Float(i % 6) * 0.085)
            debris.addChildNode(shard)
            art.crystal(shard, [0xB167F2, 0xF0BEFF, 0x7A64DE][i % 3], 0, 0, 0,
                        height * (0.075 + Float(i % 4) * 0.04), lean: sin(angle))
            let scatter = SCNAction.moveBy(x: CGFloat(cos(angle) * reach), y: CGFloat(reach * 0.28),
                                          z: CGFloat(sin(angle) * reach), duration: 0.44)
            scatter.timingMode = .easeOut
            let fall = SCNAction.moveBy(x: CGFloat(cos(angle) * reach * 0.25), y: CGFloat(-reach * 0.55),
                                       z: CGFloat(sin(angle) * reach * 0.25), duration: 0.43)
            shard.runAction(.group([
                .sequence([scatter, fall]), .rotateBy(x: 2, y: 1, z: CGFloat(angle), duration: 0.87),
                .sequence([.wait(duration: 0.34), .fadeOut(duration: 0.53)])
            ]))
        }
        debris.runAction(.sequence([.wait(duration: 0.89), .removeFromParentNode()]))
    }
}

@MainActor
final class RiftSanctuary {
    private struct Pose {
        let time: Float
        let transform: simd_float4x4
        var position: SIMD3<Float> {
            let p = transform.columns.3
            return [p.x, p.y, p.z]
        }
    }

    private struct Guardian {
        let prison: CrystalPrison
        let roaming: SCNNode
        let interference: SCNNode
        let tracers: [SCNNode]
        let home: TrailPoint
        var position: TrailPoint
        var releasedAt: Float?
        var glitchedAt: Float?
        var poses: [Pose] = []
    }

    private let map: TrailMap
    private var guardians: [Guardian] = []

    init(map: TrailMap, art: RanchArt, root: SCNNode, released: Set<Int>) {
        self.map = map
        let template = art.mold(.metaphase)
        let summitFacing = PlanetSurface.frame(map.riftPortal)
        for index in 0..<RiftJourney.guardianCount {
            let point = map.guardianPrison(index)
            let prison = CrystalPrison(.metaphase, height: 3.16, art: art, model: template.clone())
            prison.root.name = "crystal-prison:\(index)"
            prison.root.simdPosition = PlanetSurface.point(point, map.area(at: point).elevation(at: point))
            prison.root.simdOrientation = summitFacing
            root.addChildNode(prison.root)
            let roaming = template.clone()
            roaming.name = "guardian:\(index)"
            roaming.simdScale = .init(repeating: 0.82)
            root.addChildNode(roaming)
            let interference = SCNNode()
            interference.isHidden = true
            for band in 0..<5 {
                let line = art.box(interference, band.isMultiple(of: 2) ? 0x96E9FA : 0xFF9BEA,
                                   0, 0.42 + Float(band) * 0.26, 0.67,
                                   0.76 + CGFloat(band % 3) * 0.30, 0.043, 0.027, bevel: 0)
                line.geometry?.firstMaterial = art.material(band.isMultiple(of: 2) ? 0x96E9FA : 0xFF9BEA, glow: true)
                line.castsShadow = false
                line.categoryBitMask = 2
            }
            root.addChildNode(interference)
            let tracers = [0x8DF1F1, 0xF895DF, 0xD7ABFF, 0xFFD88A].map { tone in
                art.metaphaseTrace(UInt32(tone))
            }
            tracers.forEach { root.addChildNode($0) }
            let free = released.contains(index)
            prison.shell.isHidden = free
            prison.captive.isHidden = free
            roaming.isHidden = !free
            guardians.append(.init(prison: prison, roaming: roaming, interference: interference, tracers: tracers, home: point, position: point,
                                   releasedAt: free ? -100 : nil))
        }
        animate(at: 0, reduced: true)
    }

    func position(of index: Int) -> TrailPoint { guardians[index].position }

    func glow(_ index: Int, strength: Float) { guardians[index].prison.glow(strength) }

    func release(_ index: Int, at time: Float, reduced: Bool) {
        let prison = guardians[index].prison
        prison.shatter(reduced: reduced)
        prison.captive.isHidden = true
        guardians[index].roaming.isHidden = false
        guardians[index].releasedAt = time
        animate(at: time, reduced: reduced)
    }

    func glitch(_ index: Int, at time: Float) {
        guard time - (guardians[index].glitchedAt ?? -10) > 0.85 else { return }
        guardians[index].glitchedAt = time
    }

    func glitchOnContact(from previous: TrailPoint, to keeper: TrailPoint, at time: Float) {
        guard previous != keeper, map.onRiftCrown(keeper) else { return }
        let metric = PlanetSurface.metric(at: keeper, height: map.areas[TrailMap.riftSummit].walkingHeight(at: keeper))
        for index in guardians.indices where guardians[index].releasedAt != nil {
            let point = guardians[index].position
            if simd_length((keeper - point) * metric) < 0.98,
               simd_length((previous - point) * metric) >= 0.98 {
                glitch(index, at: time)
            }
        }
    }

    func animate(at time: Float, reduced: Bool) {
        for i in guardians.indices {
            guard let release = guardians[i].releasedAt else { continue }
            let home = guardians[i].home
            let age = max(0, time - release)
            let turn = age * 0.71 + Float(i) * 1.32
            let roam = min(1, age * 0.75)
            let glitchAge = max(0, time - (guardians[i].glitchedAt ?? -10))
            let vanish = max(0, min(1, glitchAge * 11, (0.72 - glitchAge) * 4))
            let slice = Int(glitchAge * 21)
            let jitter: Float = reduced ? 0 : (slice.isMultiple(of: 2) ? 0.19 : -0.19) * vanish
            let circle: TrailPoint = [cos(turn) * 0.85, sin(turn) * 0.72]
            let p = home + (reduced ? .zero : circle * roam)
            let hop = pow(abs(sin(age * 2.5 + Float(i) * 0.46)), 2.2) * 0.56
            let firstJump = age < 1.10 ? sin(age / 1.10 * .pi) * 1.40 : 0
            let lift: Float = reduced ? 0.45 : 0.20 + hop + firstJump
            let model = guardians[i].roaming
            guardians[i].position = p
            let height = map.area(at: p).walkingHeight(at: p) + lift
            let yaw = reduced ? 0 : 0.29 * sin(turn)
            PlanetSurface.place(model, at: p + [jitter, 0], height: height, yaw: yaw)
            model.opacity = CGFloat(1 - 0.94 * vanish)
            model.simdScale = [0.82 + abs(jitter), 0.82 - abs(jitter) * 0.53, 0.82]
            let interference = guardians[i].interference
            let showLines = !reduced && vanish > 0.02
            interference.isHidden = !showLines
            if showLines {
                PlanetSurface.place(interference, at: p, height: height, yaw: yaw)
                interference.opacity = CGFloat(0.57 * vanish)
                for (band, line) in interference.childNodes.enumerated() {
                    line.position.x = Float((slice * (band + 1) + band) % 7 - 3) * 0.16
                    line.scale.x = 0.38 + Float((slice + band * 3) % 5) * 0.21
                }
            }
            recordTracers(for: i, at: time, hidden: reduced || vanish > 0.08)
        }
    }

    private func recordTracers(for index: Int, at time: Float, hidden: Bool) {
        var guardian = guardians[index]
        let silhouette = guardian.roaming
        if time - (guardian.poses.last?.time ?? -1) >= 0.032 {
            guardian.poses.append(.init(time: time, transform: silhouette.simdTransform))
            guardian.poses.removeAll { time - $0.time > 0.48 }
            guardians[index].poses = guardian.poses
        }
        let delays: [Float] = [0.075, 0.145, 0.23, 0.33]
        for (i, tracer) in guardian.tracers.enumerated() {
            guard !hidden, let pose = guardian.poses.last(where: { $0.time <= time - delays[i] }) else {
                tracer.isHidden = true
                continue
            }
            let movement = simd_distance(pose.position, silhouette.simdPosition)
            tracer.isHidden = movement < 0.065
            tracer.simdTransform = pose.transform
            tracer.opacity = CGFloat(min(1, movement / 0.36) * (0.33 - Float(i) * 0.063))
        }
    }

}
