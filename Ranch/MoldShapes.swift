import SceneKit
import UIKit
import simd

extension RanchArt {
    func sculptedMold(_ kind: MoldKind, on root: SCNNode) -> Bool {
        switch kind {
        case .slinky: slinkyMold(root)
        case .bacteria: bacteriaMold(root)
        case .lacewing, .glasswing, .cicada, .emberMoth, .prismoth: wingedMold(kind, root)
        case .echo: echoMold(root)
        case .fulgurite: fulguriteMold(root)
        case .crystal, .saltlace: crystalMold(kind, root)
        case .star, .eventide: starMold(kind, root)
        case .metaphase: metaphaseMold(root)
        case .god: godMold(root)
        case .rainbow, .moonbow: rainbowMold(kind, root)
        case .dustDevil: dustDevilMold(root)
        case .kite: kiteMold(root)
        case .angel: angelMold(root)
        case .nuclear: nuclearMold(root)
        case .aluminum: aluminumMold(root)
        default: return everydayMold(kind, root)
        }
        return true
    }

    func placeMoldFace(_ kind: MoldKind, on root: SCNNode, eyes: SIMD3<Float>, scale: Float) {
        let face = SCNNode()
        face.simdScale = .init(repeating: scale)
        face.simdPosition = eyes - SIMD3<Float>(0, kind == .sad ? 0.65 : 0.73, 0.657) * scale
        root.addChildNode(face)
        moldFace(kind, on: face)
    }

    func moldLathe(
        _ root: SCNNode, profile: [(y: Float, radius: Float)], color: UInt32,
        depth: Float = 1, gloss: Bool = true, paint: ((Float, Float) -> UInt32)? = nil
    ) {
        let sides = 36
        var mesh = ScenicMesh()
        func point(_ row: Int, _ angle: Float) -> SIMD3<Float> {
            let ring = profile[row]
            return [cos(angle) * ring.radius, ring.y, sin(angle) * ring.radius * depth]
        }
        for row in profile.indices {
            for side in 0...sides {
                let angle = Float(side) * 2 * .pi / Float(sides)
                let upright = point(min(row + 1, profile.count - 1), angle) - point(max(row - 1, 0), angle)
                let tangent = point(row, angle + 0.003) - point(row, angle - 0.003)
                let normal = simd_normalize(simd_cross(upright, tangent))
                let index = UInt32(mesh.vertices.count)
                mesh.vertex(point(row, angle), normal: normal, u: Float(side) / Float(sides),
                            v: Float(row) / Float(profile.count - 1), color: paint?(profile[row].y, angle))
                if row < profile.count - 1 && side < sides {
                    let stride = UInt32(sides + 1)
                    mesh.quad(index, index + stride, index + 1, index + stride + 1)
                }
            }
        }
        node(mesh.geometry(), color, on: root, gloss: gloss)
    }

    @discardableResult
    func moldTube(_ root: SCNNode, points: [SIMD3<Float>], radius: (Float) -> Float,
                  tint: (Float) -> UInt32, sides: Int = 8, glow: Bool = false) -> SCNNode {
        let geometry = Self.moldTubeGeometry(points:points,radius:radius,tint:tint,sides:sides)
        let tube = node(geometry, 0xFFFFFF, on: root, gloss: true)
        if glow {
            let finish = material(0xFFFFFF, gloss: true).copy() as! SCNMaterial
            finish.emission.contents = pigment(tint(0.5))
            finish.emission.intensity = 0.16
            tube.geometry?.firstMaterial = finish
        }
        return tube
    }

    static func moldTubeGeometry(points: [SIMD3<Float>], radius: (Float) -> Float,
                                 tint: (Float) -> UInt32, sides: Int) -> SCNGeometry {
        var mesh = ScenicMesh()
        for (i, point) in points.enumerated() {
            let t = Float(i) / Float(points.count - 1)
            let tangent = simd_normalize(points[min(i + 1, points.count - 1)] - points[max(i - 1, 0)])
            let up: SIMD3<Float> = abs(tangent.z) < 0.91 ? [0,0,1] : [0,1,0]
            let normal = simd_normalize(simd_cross(tangent, up))
            let other = simd_cross(tangent, normal)
            let size = radius(t)
            let color = tint(t)
            for side in 0...sides {
                let angle = Float(side) * 2 * .pi / Float(sides)
                let outward = cos(angle) * normal + sin(angle) * other
                let index = UInt32(mesh.vertices.count)
                mesh.vertex(point + outward * size, normal: outward, u: Float(side) / Float(sides), v: t, color: color)
                if i < points.count - 1 && side < sides {
                    let stride = UInt32(sides + 1)
                    mesh.quad(index, index + 1, index + stride, index + stride + 1)
                }
            }
        }
        return mesh.geometry()
    }

    private func slinkyMold(_ root: SCNNode) {
        let posture = SlinkyRig.rest
        let coil = node(posture.mesh.copy() as! SCNGeometry,0xFFFFFF,on:root,gloss:true)
        coil.name = MoldJoint.spring.rawValue
        let first = oval(root,0xFCA9C9,posture.start.x,posture.start.y,posture.start.z,0.056,0.056,0.056,gloss:true)
        let last = oval(root,0xCFA5F3,posture.end.x,posture.end.y,posture.end.z,0.056,0.056,0.056,gloss:true)
        first.name = MoldJoint.springStart.rawValue
        last.name = MoldJoint.springEnd.rawValue
        let face = SCNNode()
        face.name = MoldJoint.springFace.rawValue
        face.simdPosition = posture.face
        root.addChildNode(face)
        box(face,0xDA94D9,0,0,0,0.41,0.29,0.13,bevel:0.061).eulerAngles.z = -0.21
        placeMoldFace(.slinky,on:face,eyes:[0,0.04,0.085],scale:0.37)
    }

    private func bacteriaMold(_ root: SCNNode) {
        let cell = SCNNode()
        cell.simdPosition = [0,0.68,0]
        cell.eulerAngles = .init(0.06,0.18,-1.0)
        root.addChildNode(cell)
        let radius: Float = 0.43
        let caps = (0...8).map { i -> (Float, Float) in
            let t = Float(i) * .pi / 16
            return (0.53 + radius * sin(t), max(0.002, radius * cos(t)))
        }
        let bottom = caps.reversed().map { (-$0.0, $0.1) }
        let band: [(Float, Float)] = [(-0.045,radius),(-0.027,radius * 1.02),(0.027,radius * 1.02),(0.045,radius)]
        moldLathe(cell, profile: bottom + band + caps, color: 0xFFFFFF) { y, angle in
            let tint: UInt32 = abs(y) <= 0.03 ? 0xA8D569 : y < 0 ? 0x61C593 : 0xE9F58D
            return blendPigments(tint, 0xF4FBC8, 0.12 * (1 + sin(angle)) * 0.5)
        }
        for i in 0..<14 {
            let angle = Float(i) * 2.39996
            let y = Float(i % 5 - 2) * 0.22
            let surface: SIMD3<Float> = [cos(angle),0,sin(angle)]
            let base = surface * 0.416 + [0,y,0]
            let tip = base + surface * 0.076 + [0,0.042,0]
            if tip.z < 0.29 { beam(cell, 0xA3DC7F, base, tip, 0.024) }
        }
        placeMoldFace(.bacteria, on: root, eyes: [0,0.75,0.42], scale: 0.73)
    }

    private func crystalMold(_ kind: MoldKind, _ root: SCNNode) {
        if kind == .saltlace {
            let shards: [(x: Float, z: Float, height: Float, lean: Float)] = [
                (-0.39,0.13,1.38,0.62), (0.05,0.07,1.48,-0.05), (0.37,0.18,1.16,-0.68),
                (-0.29,-0.13,1.06,0.22), (0.21,-0.23,1.78,-0.38), (0.52,-0.14,0.83,-0.90),
                (-0.50,-0.17,0.83,0.81), (-0.13,0.02,0.64,0.29), (0.52,0.22,0.65,-0.92)
            ]
            for (i, shard) in shards.enumerated() {
                let color = i.isMultiple(of: 2) ? UInt32(0xE1C8B6) : 0xF9E0D5
                crystal(root, color, shard.x,0.05,shard.z,shard.height,lean:shard.lean,width:1.13)
            }
            placeMoldFace(kind, on: root, eyes: [0.036,0.63,0.351], scale: 0.73)
            return
        }
        let palettes: [UInt32] = [0x7650CF,0xB188EC,0x699AD9,0xC38FE5]
        crystal(root, palettes[0], 0,0.015,0.04,1.70, lean: -0.07, width: 1.83)
        crystal(root, palettes[1], -0.37,0.05,0.08,1.26, lean: 0.38, width: 1.51)
        crystal(root, palettes[2], 0.43,0.02,0.14,1.04, lean: -0.52, width: 1.61)
        crystal(root, palettes[3], -0.13,0.03,-0.29,1.39, lean: 0.26, width: 1.24)
        crystal(root, palettes[3], 0.37,0.02,-0.25,0.73, lean: -0.72, width: 1.21)
        placeMoldFace(kind, on: root, eyes: [0.08,0.72,0.56], scale: 0.78)
    }

    private func starMold(_ kind: MoldKind, _ root: SCNNode) {
        let pointsCount = kind == .star ? 5 : 4
        let points = (0..<(pointsCount * 2)).map { i -> CGPoint in
            let a = Double(i) * .pi / Double(pointsCount)
            let r = i.isMultiple(of: 2) ? 1.075 : kind == .star ? 0.53 : 0.43
            let width = kind == .star ? 1.0 : 0.79
            return .init(x: sin(a) * r * width, y: cos(a) * r)
        }
        let shape = SCNShape(path: roundedMoldPath(points, rounding: 0.20), extrusionDepth: 0.49)
        shape.chamferRadius = 0.10
        node(shape, kind == .star ? 0xFFD76A : 0x7C6DCA, at: .init(0,0.89,0), on: root, gloss: true)
        placeMoldFace(kind, on: root, eyes: [0,0.95,0.283], scale: 0.95)
        if kind == .eventide {
            for (x, y): (Float, Float) in [(-0.48,0.90),(0.50,0.91),(-0.13,0.49),(0.10,0.46),(0,1.58)] {
                oval(root, 0xF2C98D, x, y, 0.23, 0.044, 0.049, 0.031, glow: true)
            }
        }
    }

    private func echoMold(_ root: SCNNode) {
        let bell = node(SCNTorus(ringRadius: 0.32, pipeRadius: 0.12), 0x66ACE9, at: .init(0,0.79,0.10), on: root, gloss: true)
        bell.eulerAngles.x = .pi / 2
        oval(root, 0x9AD9FF, 0,0.79,0.093, 0.31,0.31,0.18, gloss: true)
        let colors: [UInt32] = [0xA6E8FF,0x78BAF7,0x7664DD]
        for (index, color) in colors.enumerated() {
            let radius = 0.55 + Float(index) * 0.22
            let wavePair = SCNNode()
            wavePair.name = MoldJoint.echoWave.rawValue
            wavePair.position.y = 0.80
            root.addChildNode(wavePair)
            for side: Float in [-1,1] {
                let wave = (0...24).map { step -> SIMD3<Float> in
                    let t = Float(step) / 24
                    let a = (t - 0.5) * (1.28 + Float(index) * 0.13)
                    return [side * cos(a) * radius, sin(a) * radius, -Float(index) * 0.084 + 0.10 * cos(a)]
                }
                let pulse = moldTube(wavePair, points: wave, radius: { 0.030 + 0.042 * sin(.pi * $0) },
                         tint: { _ in color }, glow: true)
                pulse.castsShadow = false
            }
        }
        placeMoldFace(.echo, on: root, eyes: [0,0.84,0.271], scale: 0.68)
    }

    private func fulguriteMold(_ root: SCNNode) {
        let branches: [[SIMD3<Float>]] = [
            [[-0.40,0.18,0.02],[0.04,0.39,0.04],[-0.16,0.76,0.02],[0.14,1.03,0],[0.01,1.30,0.02],[0.51,1.87,0.08]],
            [[-0.12,0.77,0.01],[-0.45,0.89,-0.05],[-0.65,1.18,-0.08],[-0.92,1.42,-0.08]],
            [[0.11,1.01,-0.01],[0.41,1.02,-0.13],[0.68,1.26,-0.14]],
            [[0.04,0.39,0.02],[0.48,0.28,-0.10],[0.71,0.10,-0.07]],
        ]
        for (index, points) in branches.enumerated() {
            let trunk: Float = index == 0 ? 0.176 : 0.102
            moldTube(root, points: points, radius: { max(0.017, trunk * (1 - $0 * 0.94)) }, tint: {
                blendPigments(0x795A65, 0xC99581, 0.18 + 0.54 * sin($0 * 11) * sin($0 * 11))
            }, sides: 7)
            let seam = points.enumerated().map { i, point in
                let t = Float(i) / Float(points.count - 1)
                return point + [0,0,trunk * (0.99 - t * 0.91)]
            }
            moldTube(root, points: seam, radius: { 0.027 * (1 - 0.81 * $0) },
                      tint: { _ in 0xFFBE78 }, sides: 5, glow: true)
        }
        for (x, y, z, sx, sy): (Float, Float, Float, Float, Float) in [
            (-0.39,0.18,0.02,0.12,0.11),(-0.14,0.73,0.03,0.20,0.22),
            (0.05,0.39,0.01,0.15,0.13),(0.15,1.02,0.015,0.12,0.12)
        ] {
            foliate(root, 0xBB897D, center: [x,y,z], size: [sx,sy,sx*0.78], variant: 2)
        }
        placeMoldFace(.fulgurite, on: root, eyes: [-0.127,0.742,0.197], scale: 0.52)
    }

    private func rainbowMold(_ kind: MoldKind, _ root: SCNNode) {
        let moonlit = kind == .moonbow
        let colors: [UInt32] = moonlit
            ? [0x5657A9,0x7D85D9,0x89AEE0,0x91DADB,0xD6E8F5,0xD7AFEB,0xA574D3]
            : [0x824AD7,0x415BE6,0x2CB9CF,0x75C94E,0xF9DB49,0xF38535,0xEF497D]
        let rows = 52, sides = 72
        var mesh = ScenicMesh()
        for row in 0...rows {
            let t = Float(row) / Float(rows)
            let a = (t - 0.5) * (moonlit ? 4.41 : 3.42)
            let radial: SIMD3<Float> = [sin(a),cos(a),0]
            let center = radial * (moonlit ? 0.72 : 0.70) + [0,moonlit ? 0.60 : 0.25,0]
            let end = max(0.008, min(1, min(t, 1 - t) * 14))
            let flare = sqrt(end * (2 - end))
            for side in 0...sides {
                let b = Float(side) * 2 * .pi / Float(sides)
                let normal = radial * cos(b) + [0,0,sin(b)]
                let thickness = moonlit ? 0.23 * (0.54 + 0.46 * max(0, cos(a))) : 0.345
                let point = center + normal * (flare * thickness)
                let wave = 0.105 * sin(a * 4.4 + sin(b * 2.4)) * sin(b)
                let ramp = min(5.999, max(0, (0.5 + cos(b) * 0.49 + wave) * 6))
                let i = Int(ramp)
                let tint = blendPigments(colors[i], colors[i + 1], ramp - Float(i))
                let index = UInt32(mesh.vertices.count)
                mesh.vertex(point, normal: normal, u: t, v: Float(side) / Float(sides), color: tint)
                if row < rows && side < sides {
                    let stride = UInt32(sides + 1)
                    mesh.quad(index,index + 1,index + stride,index + stride + 1)
                }
            }
        }
        node(mesh.geometry(), 0xFFFFFF, on: root, gloss: true)
        placeMoldFace(kind, on: root, eyes: [0,moonlit ? 1.34 : 0.984,moonlit ? 0.231 : 0.354], scale: moonlit ? 0.50 : 0.65)
        if moonlit {
            for (x, y, z): (Float, Float, Float) in [(-0.42,1.16,0.19),(0.50,1.09,0.17),(0.68,0.85,0.13)] {
                oval(root, 0xEEF1FD, x,y,z,0.028,0.043,0.023,glow:true)
            }
        }
    }

    private func godMold(_ root: SCNNode) {
        moldLathe(root, profile: [(0.025,0.007),(0.05,0.55),(0.10,0.77),(0.27,0.88),(0.47,0.88),
                                  (0.66,0.77),(0.87,0.68),(1.02,0.62),(1.15,0.46),(1.24,0.006)],
                   color: 0xFFEDC9, depth: 0.81)
        placeMoldFace(.god, on: root, eyes: [0,0.67,0.62], scale: 1.02)
        let gold: UInt32 = 0xEFB547
        let sides = 70
        var crown = ScenicMesh()
        for i in 0...sides {
            let a = Float(i) * 2 * .pi / Float(sides)
            let crest = pow(max(0, cos(a * 7 - .pi / 2)), 1.42)
            let y = 1.31 + 0.65 * crest
            let radius = 0.81 + 0.15 * crest
            let outward: SIMD3<Float> = [cos(a),0,sin(a)]
            let index = UInt32(crown.vertices.count)
            crown.vertex(outward * 0.66 + [0,0.99,0], normal: outward, u: 0, v: 0, color: 0xBC792D)
            crown.vertex(outward * radius + [0,y,0], normal: outward, u: 0, v: 1,
                         color: blendPigments(gold,0xFFF2A0,0.30 + crest * 0.52))
            if i < sides { crown.quad(index,index+1,index+2,index+3) }
        }
        let crownBand = node(crown.geometry(), 0xFFFFFF, on: root, gloss: true)
        let metal = material(0xFFFFFF, gloss: true).copy() as! SCNMaterial
        metal.isDoubleSided = true
        crownBand.geometry?.firstMaterial = metal
        hoop(root, 0xFFDB71, 0.665, 0.071, 0,1.02,0)
        hoop(root, 0xFFEB9C, 0.72, 0.038, 0,1.14,0)
        for i in 0..<7 {
            let a = (Float(i) + 0.25) * 2 * .pi / 7
            oval(root, 0xFFE991, cos(a) * 0.963,1.97,sin(a) * 0.963, 0.083,0.091,0.083, gloss: true)
            let gem = SCNSphere(radius: 0.123)
            gem.segmentCount = 6
            node(gem, i.isMultiple(of: 2) ? 0xCF5F96 : 0x75CBB5,
                 at: .init(cos(a) * 0.80,1.34,sin(a) * 0.80), on: root, gloss: true)
        }
    }
}

func roundedMoldPath(_ points: [CGPoint], rounding: CGFloat) -> UIBezierPath {
    func inset(_ corner: CGPoint, toward neighbor: CGPoint) -> CGPoint {
        .init(x: corner.x + (neighbor.x - corner.x) * rounding,
              y: corner.y + (neighbor.y - corner.y) * rounding)
    }
    let path = UIBezierPath()
    for (i, point) in points.enumerated() {
        let start = inset(point, toward: points[(i + points.count - 1) % points.count])
        let end = inset(point, toward: points[(i + 1) % points.count])
        if i == 0 { path.move(to: start) } else { path.addLine(to: start) }
        path.addQuadCurve(to: end, controlPoint: point)
    }
    path.close()
    return path
}
