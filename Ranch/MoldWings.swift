import SceneKit
import UIKit
import simd

extension RanchArt {
    func wingedMold(_ kind: MoldKind, _ root: SCNNode) {
        let color = kind.entry.color
        let ink: UInt32 = 0x4D4668
        switch kind {
        case .cicada:
            oval(root, 0x65734E, 0,0.62,0.03, 0.41,0.60,0.39, gloss: true)
            oval(root, 0xA6B376, 0,1.08,0.14, 0.52,0.31,0.38, gloss: true)
            for side: Float in [-1,1] {
                wing(root, side: side, at: [0.13,1.07,0.02],
                     outline: [[0,0],[0.34,0.11],[0.65,-0.10],[0.61,-0.56],[0.35,-0.98],[0.12,-0.68]],
                     veins: [(0,3),(0,4),(0,2),(5,3),(5,2)], fill: 0xDFCE9C, edge: 0x8D936C,
                     opacity: 0.81, rim: 0.036, sweep: -0.52)
                oval(root, 0x685840, side * 0.39,1.13,0.393, 0.165,0.154,0.126, gloss: true)
                oval(root, 0xFFEAAD, side * 0.39 - 0.038,1.18,0.502, 0.048,0.048,0.027)
                beam(root, ink, [side*0.25,1.24,0.25], [side*0.38,1.44,0.27], 0.027)
            }
            oval(root, 0x5A4C4F, 0,0.94,0.497, 0.077,0.038,0.025)
        default:
            let butterfly = kind == .glasswing
            let moth = kind == .emberMoth || kind == .prismoth
            let width: Float = moth ? 0.38 : butterfly ? 0.30 : 0.29
            oval(root, color, 0,0.55,0.048, width,0.54,0.28, gloss: true)
            oval(root, color, 0,0.92,0.11, width * 1.04,0.30,0.285, gloss: true)
            placeMoldFace(kind, on: root, eyes: [0,0.97,0.385], scale: moth ? 0.73 : 0.61)
            for side: Float in [-1,1] {
                let tip: SIMD3<Float> = [side * (butterfly ? 0.40 : 0.32),moth ? 1.51 : 1.55,0.12]
                beam(root, ink, [side*0.14,1.11,0.09], tip, moth ? 0.033 : 0.022)
                oval(root, moth ? 0xFFD98F : color, tip.x,tip.y,tip.z, 0.062,0.052,0.045, gloss: true)
                switch kind {
                case .lacewing:
                    wing(root, side: side, at: [0.13,0.84,-0.05],
                         outline: [[0,0],[0.38,0.48],[0.99,0.73],[1.24,0.67],[1.14,0.43],[0.55,0.18]],
                         veins: [(0,3),(1,5),(2,4),(1,4),(2,5)], fill: 0xC5FFE9, edge: 0x6DBDA8,
                         opacity: 0.35, rim: 0.021, sweep: 0.13)
                    wing(root, side: side, at: [0.11,0.66,-0.12],
                         outline: [[0,0],[0.45,0.21],[0.97,0.17],[1.10,0.06],[0.87,-0.09],[0.38,-0.12]],
                         veins: [(0,3),(1,5),(2,4),(1,4)], fill: 0xAAF3E2, edge: 0x64A9A8,
                         opacity: 0.39, rim: 0.019, sweep: 0.19)
                case .glasswing:
                    wing(root, side: side, at: [0.13,0.80,-0.07],
                         outline: [[0,0],[0.34,0.70],[0.89,0.91],[1.14,0.70],[1.08,0.39],[0.68,0.09],[0.26,-0.10]],
                         veins: [(0,2),(0,4),(0,5)], fill: 0xD4F7F7, edge: 0x906E90,
                         opacity: 0.23, rim: 0.045, sweep: 0.21)
                    wing(root, side: side, at: [0.15,0.68,-0.115],
                         outline: [[0,0],[0.65,0.22],[0.96,0.07],[0.99,-0.18],[0.78,-0.42],[0.45,-0.43],[0.17,-0.24]],
                         veins: [(0,3),(0,4)], fill: 0xE3E1FF, edge: 0x966B8D,
                         opacity: 0.25, rim: 0.041, sweep: 0.29)
                case .emberMoth:
                    let forewing = wing(root, side: side, at: [0.14,0.83,-0.07],
                         outline: [[0,0],[0.32,0.55],[0.95,0.87],[1.18,0.60],[1.13,0.36],[0.93,0.40],[0.75,0.03],[0.32,-0.11]],
                         veins: [(0,2),(0,4),(0,6)], fill: 0xDB7763, edge: 0x99515E,
                         opacity: 1, rim: 0.033, sweep: 0.25)
                    wing(root, side: side, at: [0.14,0.60,-0.12],
                         outline: [[0,0],[0.64,0.27],[0.86,0.11],[0.91,-0.16],[0.66,-0.44],[0.28,-0.38]],
                         veins: [(0,3)], fill: 0xF7B267, edge: 0xC86653,
                         opacity: 1, rim: 0.035, sweep: 0.24)
                    oval(forewing,0x4E3E5E,0.73,0.48,0.023,0.135,0.123,0.024)
                    oval(forewing,0xFFE299,0.74,0.50,0.048,0.072,0.071,0.021)
                default:
                    let forewing = wing(root, side: side, at: [0.12,0.75,-0.12],
                         outline: [[0,0],[0.38,0.76],[1.26,0.75],[0.91,0.31],[0.57,0.11]],
                         veins: [(0,2),(1,3)], fill: 0x8DDAE6, edge: 0x786AC3,
                         opacity: 0.82, rim: 0.044, sweep: 0.14)
                    wing(root, side: side, at: [0.14,0.66,-0.15],
                         outline: [[0,0],[0.69,0.08],[0.99,-0.17],[0.48,-0.39]],
                         veins: [(0,2)], fill: 0xD29BEC, edge: 0x986DC9,
                         opacity: 0.85, rim: 0.042, sweep: 0.24)
                    for (x, y, tint): (Float, Float, UInt32) in [(0.78,0.59,0xD8F6FF),(1.02,0.65,0xF0CFFF)] {
                        let light = oval(forewing,tint,x,y,0.042,0.059,0.087,0.023,glow:true)
                        light.name = SecretMoldPart.prismLights.rawValue
                        light.categoryBitMask = 2
                        light.castsShadow = false
                        light.opacity = 0
                    }
                    crystal(root, 0xC5EEFF, side*0.20,1.13,0.05,0.34, lean: side*0.57)
                }
            }
        }
    }

    func moldWingJoint(_ root: SCNNode, side: Float, at origin: SIMD3<Float>) -> SCNNode {
        let joint = SCNNode()
        joint.name = MoldJoint.wing(side).rawValue
        joint.simdPosition = origin
        root.addChildNode(joint)
        return joint
    }

    @discardableResult
    private func wing(
        _ root: SCNNode, side: Float, at origin: SIMD3<Float>, outline: [SIMD2<Float>], veins: [(Int, Int)],
        fill: UInt32, edge: UInt32, opacity: CGFloat, rim: Float, sweep: Float
    ) -> SCNNode {
        let joint = moldWingJoint(root,side:side,at:[origin.x*side,origin.y,origin.z])
        joint.eulerAngles.y = side*sweep
        let petal = SCNNode()
        petal.scale.x = side
        joint.addChildNode(petal)
        let perimeter = smoothPerimeter(outline)
        let path = UIBezierPath()
        for (i, point) in perimeter.enumerated() {
            let xy = CGPoint(x: CGFloat(point.x), y: CGFloat(point.y))
            if i == 0 { path.move(to: xy) } else { path.addLine(to: xy) }
        }
        path.close()
        let membrane = node(SCNShape(path: path, extrusionDepth: 0.008), fill, on: petal, gloss: true)
        let glaze = material(fill, gloss: true).copy() as! SCNMaterial
        glaze.transparency = opacity
        glaze.isDoubleSided = true
        glaze.writesToDepthBuffer = opacity == 1
        membrane.geometry?.firstMaterial = glaze
        membrane.castsShadow = opacity == 1
        let seam = perimeter + [perimeter[0]]
        moldTube(petal, points: seam.map { [$0.x,$0.y,0.006] }, radius: { _ in rim }, tint: { _ in edge })
        let thread = blendPigments(fill, edge, 0.64)
        for (a, b) in veins {
            let start = outline[a], end = outline[b]
            let middle = (start + end) * 0.5 + [0,0.055]
            moldTube(petal, points: [[start.x,start.y,0.017],[middle.x,middle.y,0.021],[end.x,end.y,0.017]],
                     radius: { _ in max(0.009, rim * 0.36) }, tint: { _ in thread }, sides: 5)
        }
        return petal
    }

    private func smoothPerimeter(_ outline: [SIMD2<Float>]) -> [SIMD2<Float>] {
        outline.indices.flatMap { i in
            let point = outline[i]
            let before = simd_mix(point, outline[(i + outline.count - 1) % outline.count], SIMD2(repeating: 0.22))
            let after = simd_mix(point, outline[(i + 1) % outline.count], SIMD2(repeating: 0.22))
            return (0...4).map { step in
                let t = Float(step) / 4, u = 1 - t
                return before * (u*u) + point * (2*u*t) + after * (t*t)
            }
        }
    }
}
