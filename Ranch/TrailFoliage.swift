import SceneKit

/// Keep distant flowers in a single mesh per patch. Nearby stems bend around passing bodies.
final class TrailFoliage {
    private struct Stem {
        let node: SCNNode
        let point: TrailPoint
        let frame: simd_quatf
        let yaw: simd_quatf
        var lean = TrailPoint.zero
    }
    private final class Patch {
        let live = SCNNode()
        var still: SCNNode?
        var stems: [Stem] = []
    }
    private static let cellSize: Float = 8
    private var moving = Set<SIMD2<Int32>>()
    private var patches: [SIMD2<Int32>:Patch] = [:]

    func add(_ node: SCNNode, at p: TrailPoint, yaw: Float) {
        let key = SIMD2<Int32>(Int32(floor(p.x/Self.cellSize)),Int32(floor(p.y/Self.cellSize)))
        let patch = patches[key] ?? Patch()
        patch.live.addChildNode(node)
        patch.stems.append(Stem(node:node,point:p,frame:PlanetSurface.frame(p),yaw:simd_quatf(angle:yaw,axis:[0,1,0])))
        patches[key] = patch
    }

    func mount(on root: SCNNode) {
        for patch in patches.values {
            let still = patch.live.flattenedClone()
            patch.still = still
            patch.live.isHidden = true
            root.addChildNode(still)
            root.addChildNode(patch.live)
        }
    }

    func update(contacts: [TrailPoint], dt: Float, reduced: Bool) {
        let reach: Float = 1.28
        var nearby: [SIMD2<Int32>:[TrailPoint]] = [:]
        for body in contacts {
            let low = (body-TrailPoint(repeating:reach))/Self.cellSize
            let high = (body+TrailPoint(repeating:reach))/Self.cellSize
            for x in Int32(floor(low.x))...Int32(floor(high.x)) {
                for z in Int32(floor(low.y))...Int32(floor(high.y)) {
                    nearby[[x,z],default:[]].append(body)
                }
            }
        }
        for key in moving.union(nearby.keys) {
            guard let patch = patches[key] else { continue }
            let bodies = nearby[key] ?? []
            var bending = false
            for i in patch.stems.indices {
                let stem = patch.stems[i]
                var bend = TrailPoint.zero
                for body in bodies {
                    let away = stem.point-body, d2 = simd_length_squared(away)
                    guard d2 < reach*reach else { continue }
                    let d = sqrt(d2), strength = 1-d/reach
                    bend += away/max(0.34,d)*strength*strength*(reduced ? 0.42 : 1.18)
                }
                if bend == .zero && stem.lean == .zero { continue }
                let lean = stem.lean+(bend-stem.lean)*min(1,dt*(bodies.isEmpty ? 6 : 12))
                let tilt = simd_length(lean)
                if tilt < 0.008 {
                    patch.stems[i].lean = .zero
                    stem.node.simdOrientation = stem.frame*stem.yaw
                } else {
                    bending = true
                    patch.stems[i].lean = lean
                    let turn = simd_quatf(angle:min(0.85,tilt),axis:SIMD3(lean.y,0,-lean.x)/tilt)
                    stem.node.simdOrientation = stem.frame*turn*stem.yaw
                }
            }
            if bending != moving.contains(key) {
                patch.live.isHidden = !bending
                patch.still?.isHidden = bending
                if bending { moving.insert(key) } else { moving.remove(key) }
            }
        }
    }
}
