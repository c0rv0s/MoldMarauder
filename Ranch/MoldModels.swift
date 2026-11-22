import SceneKit
import UIKit
import simd

struct WormModel {
    let root: SCNNode
    let segments: [SCNNode]
    let head: SCNNode
    let mouth: SCNNode
}

extension RanchArt {
    private static let jellyBody: SCNGeometry = {
        let rings: [(y: Float, radius: Float)] = [
            (0.015,0.02),(0.035,0.67),(0.10,0.95),(0.21,1.03),(0.35,1.02),
            (0.52,0.975),(0.70,0.94),(0.88,0.85),(1.04,0.69),(1.16,0.46),(1.22,0.22),(1.235,0.005)
        ]
        let sides = 24
        func point(_ row: Int, _ a: Float) -> SIMD3<Float> {
            let (y,r) = rings[row]
            let foot = max(0,1-y/0.48)
            let scallop = 1 + foot*(0.085*cos(6*a+0.45) + 0.035*sin(3*a))
            return [cos(a)*r*scallop*0.80, y + foot*r*(0.5+0.5*sin(6*a))*0.055, sin(a)*r*scallop*0.716]
        }
        var mesh = ScenicMesh()
        for row in rings.indices {
            for side in 0...sides {
                let u = Float(side) / Float(sides), angle = u * 2 * .pi
                let up = point(min(row+1,rings.count-1),angle)-point(max(row-1,0),angle)
                let around = point(row,angle+0.007)-point(row,angle-0.007)
                mesh.vertex(point(row,angle),normal:simd_normalize(simd_cross(up,around)),
                            u:u,v:rings[row].y/1.235)
                if row < rings.count-1 && side < sides {
                    let k = UInt32(row*(sides+1)+side), stride = UInt32(sides+1)
                    mesh.quad(k,k+stride,k+1,k+stride+1)
                }
            }
        }
        return mesh.geometry()
    }()

    func mold(_ kind: MoldKind, flattenStaticParts: Bool = true) -> SCNNode {
        let entry = kind.entry
        let root = SCNNode()
        if kind == .invisible {
            moldFace(kind,on:root)
            root.enumerateChildNodes { child, _ in child.castsShadow = false }
            return root
        }
        if kind == .x {
            let body = node(Self.jellyBody.copy() as! SCNGeometry,0x000000,on:root)
            body.geometry?.firstMaterial = Self.xBlack
            for side: Float in [-1,1] {
                let eye = oval(root,0xFFFFFF,side*0.263,0.72,0.641,0.103,0.139,0.071)
                eye.eulerAngles.y = side*0.31
                eye.geometry?.firstMaterial = Self.xWhite
                eye.castsShadow = false
            }
            return root
        }
        if sculptedMold(kind, on: root) {
            return root
        }

        let color = entry.color
        let body = node(Self.jellyBody.copy() as! SCNGeometry, color, on: root)
        body.geometry?.firstMaterial = material(color)
        if kind == .sad { body.scale.x = 0.94 }
        if kind == .cave { body.scale.y = 0.94 }
        if kind == .cave {
            oval(root, color, 0.10, 0.39, 0.13, 0.73, 0.39, 0.64, gloss: true)
        }

        moldFace(kind, on: root)

        if signature(kind,on:root) {
            return !flattenStaticParts || kind.isSecret || kind == .hypno || entry.style == .wings ? root : root.flattenedClone()
        }
        switch entry.style {
        case .sprout, .olive:
            let leafColor: UInt32 = kind == .orange ? 0x78BC6D : 0x55AA5B
            beam(root, leafColor, [0,1.16,0], [0.06,1.49,0], 0.043)
            oval(root, 0xACED68, -0.14, 1.425, 0, 0.25, 0.088, 0.13).eulerAngles.z = -0.46
            oval(root, leafColor, 0.22, 1.49, 0, 0.24, 0.082, 0.14).eulerAngles.z = 0.4
        case .shards:
            let tint: UInt32 = 0xC6B9F3
            for (i,x): (Int,Float) in [(0,-0.33),(1,0),(2,0.36)] {
                crystal(root, tint, x, 0.93, -0.11 + Float(i % 2) * 0.06, i == 1 ? 0.53 : 0.39, lean: x)
            }
        case .horns, .points:
            for side: Float in [-1,1] {
                let horn = node(SCNCone(topRadius: 0.02, bottomRadius: 0.147, height: 0.48),
                                kind == .angry ? 0xF9CA86 : 0xF3BFE5, at: .init(side * 0.52, 1.14, -0.10), on: root)
                horn.eulerAngles.z = side * -0.43
            }
            if entry.style == .points {
                for i in 0..<5 {
                    let a = Float(i) * .pi / 2.5
                    oval(root, 0xCB91DA, 0.63 * cos(a), 0.56, 0.54 * sin(a), 0.21, 0.18, 0.22, gloss: true)
                }
            }
        case .droop:
            for side: Float in [-1,1] {
                let ear = oval(root, color, side * 0.63, 0.76, -0.12, 0.208, 0.50, 0.223, gloss: true)
                ear.eulerAngles.z = side * 0.54
            }
            if kind == .sad { oval(root, 0xADDBFF, 0.37, 0.59, 0.66, 0.056, 0.093, 0.028, gloss: true) }
        case .antenna:
            for side: Float in [-1,1] {
                beam(root, 0x508B92, [side * 0.24,1.11,0], [side * 0.34,1.51,0.03], 0.041)
                oval(root, 0xD1FDC1, side * 0.34, 1.51, 0.03, 0.103, 0.106, 0.106, glow: true)
            }
        case .freckles, .spots, .seeds, .stitch:
            let tint: UInt32
            switch entry.style {
            case .freckles: tint = 0xA75F69
            case .seeds: tint = 0xFFF0B7
            case .stitch: tint = 0x546F63
            default: tint = 0xF0E79D
            }
            for i in 0..<9 {
                let a = Float(i) * 2.39996
                let r = i.isMultiple(of: 2) ? Float(0.67) : 0.49
                let dot = oval(root, tint, cos(a) * r, i.isMultiple(of: 2) ? 0.87 : 1.08, sin(a) * r * 0.90,
                               0.071, 0.049, 0.053)
                dot.eulerAngles.y = a
            }
            if entry.style == .seeds {
                for i in 0..<5 {
                    let leaf = oval(root, 0x77AF63, 0, 1.23, 0, 0.14, 0.05, 0.28)
                    leaf.eulerAngles.y = Float(i) * 1.25
                    leaf.position.x = cos(Float(i) * 1.25) * 0.12
                }
            }
        case .petals:
            for i in 0..<5 {
                let a = Float(i) * .pi * 2 / 5
                let petal = oval(root, 0xFFC3E6, cos(a) * 0.23, 1.24, sin(a) * 0.23,
                                 0.20, 0.071, 0.155)
                petal.eulerAngles.y = -a
            }
            oval(root, 0xFFCC76, 0, 1.31, 0, 0.138, 0.078, 0.140, glow: true)
        case .spiral, .halo:
            let colors: [UInt32] = [0xE2C5FF,0xA5EDF4,0xF8EEAA]
            for i in 0..<(entry.style == .halo ? 1 : 3) {
                let y: Float = entry.style == .halo ? 1.53 : 1.20 + Float(i) * 0.13
                let ring = hoop(root, colors[i], 0.39 - CGFloat(i) * 0.072, 0.040, 0, y, -0.06, glow: true)
                ring.eulerAngles.z = 0.12 + Float(i) * 0.15
            }
        case .circuit:
            body.geometry?.firstMaterial = Self.circuitSurface
            let mold = flattenStaticParts ? root.flattenedClone() : root
            circuitCap(on: mold)
            return mold
        case .metal:
            for side: Float in [-1,1] {
                let plate = box(root,0xE7E0F1,side*0.59,0.88,0.03,0.36,0.29,0.33)
                plate.eulerAngles.z = side * -0.45
            }
        case .bones:
            for x: Float in [-0.4,0.4] {
                beam(root, 0xF9E3C7, [x-0.10,0.95,-0.10], [x+0.10,1.24,-0.10], 0.066)
                oval(root, 0xF9E3C7, x+0.10, 1.24, -0.10, 0.12, 0.093, 0.10)
            }
        case .drop, .cloud, .storm, .cup, .crown, .helmet, .shell, .magma, .spring, .rainbow, .star, .hologram,
             .wings, .glass, .mask, .kite, .nuclear:
            break
        }
        return flattenStaticParts ? root.flattenedClone() : root
    }

    private static let xBlack = unlitMoldSurface(.black)
    private static let xWhite = unlitMoldSurface(.white)

    private static func unlitMoldSurface(_ color: UIColor) -> SCNMaterial {
        let surface = SCNMaterial()
        surface.lightingModel = .constant
        surface.diffuse.contents = color
        return surface
    }

    func moldFace(_ kind: MoldKind, on root: SCNNode) {
        let ink: UInt32 = 0x332346
        let eyeHeight: Float = kind == .sad ? 0.65 : 0.73
        for side: Float in [-1, 1] {
            let x = side * 0.278
            oval(root, ink, x, eyeHeight, 0.657, 0.102, kind == .angry ? 0.119 : 0.129, 0.076, gloss: true)
            oval(root, 0xFFF9ED, x - 0.020, eyeHeight + 0.039, 0.720, 0.034, 0.035, 0.024)
            let cheek = oval(root, kind == .angry ? 0xF96761 : 0xF9A3AD, side * 0.427, 0.54, 0.602, 0.100, 0.049, 0.037)
            cheek.eulerAngles.y = side * 0.38
            if kind == .angry {
                beam(root, ink, [side * 0.13,0.846,0.714], [side * 0.34,0.894,0.660], 0.032)
            }
        }

        if kind == .circuit {
            let smile = roundedMoldPath([
                .init(x: -0.115, y: 0.060), .init(x: -0.075, y: 0.060), .init(x: -0.075, y: 0.025),
                .init(x: 0.075, y: 0.025), .init(x: 0.075, y: 0.060), .init(x: 0.115, y: 0.060),
                .init(x: 0.115, y: 0), .init(x: 0.075, y: 0), .init(x: 0.075, y: -0.018),
                .init(x: -0.075, y: -0.018), .init(x: -0.075, y: 0), .init(x: -0.115, y: 0)
            ], rounding: 0.06)
            node(SCNShape(path: smile, extrusionDepth: 0.025), ink, at: .init(0, 0.475, 0.733), on: root)
            return
        }
        let mouth = UIBezierPath()
        if kind == .disaffected || kind == .sick {
            mouth.move(to:CGPoint(x:-0.11,y:0.05))
            mouth.addLine(to:CGPoint(x:0.10,y:0.034)); mouth.addLine(to:CGPoint(x:0.10,y:0.009))
            mouth.addLine(to:CGPoint(x:-0.11,y:0.019))
        } else if kind == .sad {
            mouth.move(to: CGPoint(x: -0.11, y: 0))
            mouth.addQuadCurve(to: CGPoint(x: 0.11, y: 0), controlPoint: CGPoint(x: 0, y: 0.17))
            mouth.addQuadCurve(to: CGPoint(x: -0.11, y: 0), controlPoint: CGPoint(x: 0, y: 0.105))
        } else {
            mouth.move(to: CGPoint(x: -0.13, y: 0.081))
            mouth.addQuadCurve(to: CGPoint(x: 0.13, y: 0.084), controlPoint: CGPoint(x: 0, y: 0.035))
            mouth.addQuadCurve(to: CGPoint(x: -0.13, y: 0.081), controlPoint: CGPoint(x: 0, y: -0.13))
        }
        mouth.close()
        node(SCNShape(path: mouth, extrusionDepth: 0.025), ink, at: .init(0, 0.43, 0.706), on: root)
        if kind != .sad && kind != .disaffected && kind != .sick {
            oval(root, 0xF29DAF, 0.027, 0.443, 0.723, 0.051, 0.025, 0.017)
        }
    }

    func worm() -> WormModel {
        let root = SCNNode()
        let colors: [UInt32] = [0x924979, 0xA95180, 0xBF5F8D, 0xD96D97]
        let segments = colors.enumerated().map { index, color in
            let section = SCNNode()
            let growth = Float(index) * 0.048
            oval(section,color,0,0.26+growth,0,0.29+growth,0.25+growth,0.39,gloss:true)
            oval(section,0xEA91AE,0,0.49+growth*1.6,-0.048,0.10+growth,0.032,0.13,gloss:true)
            let segment = section.flattenedClone()
            segment.position.z = -1.27 + Float(index) * 0.36
            root.addChildNode(segment)
            return segment
        }

        let head = SCNNode()
        head.position = .init(0,0.77,0.37)
        root.addChildNode(head)
        oval(head,0xED8AA6,0,-0.053,0,0.49,0.48,0.45,gloss:true)
        let mouth = SCNNode()
        mouth.position = .init(0,-0.155,0.397)
        head.addChildNode(mouth)
        oval(mouth,0x683356,0,0,0,0.227,0.127,0.048)
        oval(mouth,0xDB779B,0,-0.047,0.033,0.124,0.045,0.024)
        for side: Float in [-1,1] {
            oval(head,0x56274D,side*0.193,0.057,0.40,0.089,0.088,0.048)
            oval(head,0xFFF3DF,side*0.193-0.021,0.085,0.447,0.024,0.025,0.013)
            beam(head,0x83456E,[side*0.11,0.178,0.389],[side*0.27,0.195,0.334],0.023)
            let tooth = node(SCNCone(topRadius: 0.055, bottomRadius: 0, height: 0.113), 0xFFF2D7,
                             at: .init(side * 0.094, 0.071, 0.043), on: mouth)
            tooth.eulerAngles.z = side * 0.15
        }
        return WormModel(root:root,segments:segments,head:head,mouth:mouth)
    }

    func wormHole(tint: UInt32) -> SCNNode {
        let root = SCNNode()
        oval(root,0x382942,0,0.029,0,0.77,0.022,0.67)
        for index in 0..<9 {
            let angle = Float(index) * .pi * 2 / 9
            let radius = 0.17 + Float(index % 3) * 0.037
            let clod = oval(root, tint, cos(angle)*0.70, 0.041, sin(angle)*0.60, radius,0.072,radius*0.76)
            clod.eulerAngles.y = angle
        }
        return root.flattenedClone()
    }

    func makeFaerie() -> SCNNode {
        let root = SCNNode()
        oval(root, 0xFFE19B, 0, 0, 0, 0.24, 0.28, 0.22, glow: true)
        for side: Float in [-1,1] {
            let wing = oval(root, 0xFFE1F0, side * 0.34, 0.11, -0.04, 0.29, 0.13, 0.084, glow: true)
            wing.eulerAngles.z = side * 0.52
            oval(root, 0x5B3A61, side * 0.086, 0.035, 0.196, 0.031, 0.04, 0.024)
        }
        return root.flattenedClone()
    }
}
