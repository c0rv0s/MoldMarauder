import SceneKit
import UIKit
import simd

extension RanchArt {
    func everydayMold(_ kind: MoldKind, _ root: SCNNode) -> Bool {
        switch kind {
        case .water, .dewdrop: dropMold(kind, root)
        case .cloud, .lullaby, .storm: cloudMold(kind, root)
        case .parasol, .velvetGill, .morel, .lanterncap, .puffball: mushroomMold(kind, root)
        case .foxglove: foxgloveMold(root)
        case .coffee: coffeeMold(root)
        case .strawberry, .orange, .olive: fruitMold(kind, root)
        case .magma, .scoria, .rock, .redOchre: stoneMold(kind, root)
        case .hologram, .mirage: projectionMold(kind, root)
        case .fireOpal, .sunstone, .glass: jewelMold(kind, root)
        case .coconut, .ammonite, .bogPearl: shellMold(kind, root)
        default: return false
        }
        return true
    }

    private func dropMold(_ kind: MoldKind, _ root: SCNNode) {
        let dew = kind == .dewdrop
        let width: Float = dew ? 0.55 : 0.78
        let height: Float = dew ? 1.80 : 1.55
        let body = SCNNode()
        body.eulerAngles.z = dew ? -0.13 : 0
        root.addChildNode(body)
        let profile: [(Float, Float)] = [(0,0.01),(0.025,0.50),(0.10,0.83),(0.20,1),(0.35,0.96),
                                        (0.53,0.79),(0.67,0.58),(0.80,0.35),(0.91,0.18),(1,0.006)]
        moldLathe(body, profile: profile.map { ($0.0 * height, $0.1 * width) }, color: 0xFFFFFF, depth: 0.82) { y, _ in
            blendPigments(kind.entry.color, dew ? 0xDEFDF1 : 0x337ACA, dew ? y / height * 0.66 : (1 - y / height) * 0.52)
        }
        placeMoldFace(kind, on: body, eyes: [0,0.622, width * 0.78], scale: dew ? 0.76 : 0.93)
        oval(body, 0xDBF9FF, -0.33,height*0.52,width*0.54, 0.075,0.211,0.033, gloss: true).eulerAngles.z = -0.33
    }

    private func cloudMold(_ kind: MoldKind, _ root: SCNNode) {
        let tint = kind.entry.color
        let storm = kind == .storm, lullaby = kind == .lullaby
        let pillows: [(x: Float, y: Float, z: Float, width: Float, height: Float)] = lullaby
            ? [(-0.71,0.47,-0.03,0.46,0.31),(-0.28,0.57,0.04,0.54,0.36),(0.36,0.53,0.06,0.63,0.40),(0.75,0.50,-0.14,0.42,0.32)]
            : [(-0.68,0.61,-0.05,0.47,0.43),(-0.38,0.84,-0.16,0.48,0.54),(0.12,0.83,0.06,0.57,0.62),(0.61,0.63,-0.12,0.56,0.50),(0.04,0.53,0.18,0.64,0.37)]
        for (i, puff) in pillows.enumerated() {
            let amount = Float(i % 3) * 0.12
            let color = blendPigments(tint, storm ? 0x46486E : 0xFFF0FA, amount)
            oval(root, color, puff.x,puff.y,puff.z, puff.width,puff.height,0.42, gloss: true)
        }
        if storm {
            let bolt = roundedMoldPath([.init(x:0.19,y:0.48),.init(x:0.63,y:0.48),.init(x:0.42,y:0.18),
                                         .init(x:0.66,y:0.19),.init(x:0.14,y:-0.03),.init(x:0.24,y:0.23),
                                         .init(x:0.06,y:0.23)], rounding: 0.12)
            let flash = SCNShape(path: bolt, extrusionDepth: 0.13)
            flash.chamferRadius = 0.035
            node(flash, 0xFFD564, at: .init(0,0.08,0.33), on: root, glow: true)
            let strike = roundedMoldPath([.init(x:-0.09,y:0.34),.init(x:0.15,y:0.34),.init(x:0.02,y:0.06),
                                          .init(x:0.18,y:0.10),.init(x:-0.18,y:-0.31),.init(x:-0.085,y:-0.03),
                                          .init(x:-0.22,y:-0.07)], rounding:0.06)
            for _ in 0..<2 {
                let shape = SCNShape(path:strike,extrusionDepth:0.04)
                shape.chamferRadius = 0.013
                let bolt = node(shape,0xFFEE9A,on:root,glow:true)
                bolt.name = MoldJoint.lightning.rawValue
                bolt.isHidden = true
                bolt.categoryBitMask = 2
                bolt.castsShadow = false
            }
        } else if lullaby {
            for (x, y): (Float, Float) in [(-0.59,0.77),(-0.36,0.83),(0.76,0.71)] {
                oval(root, 0xF9DEC5, x,y,0.34, 0.055,0.04,0.035, glow: true)
            }
        }
        placeMoldFace(kind, on: root, eyes: [0.07,lullaby ? 0.62 : 0.72,lullaby ? 0.467 : 0.565], scale: 0.95)
    }

    private func mushroomMold(_ kind: MoldKind, _ root: SCNNode) {
        let color = kind.entry.color
        let dimensions: (stemHeight: Float, stemWidth: Float, capWidth: Float, capHeight: Float)
        switch kind {
        case .lanterncap: dimensions = (0.86,0.39,0.76,0.54)
        case .parasol: dimensions = (1.18,0.27,1.04,0.40)
        case .velvetGill: dimensions = (0.82,0.36,0.94,0.34)
        case .morel: dimensions = (0.66,0.32,0.53,1.08)
        default: dimensions = (0.39,0.43,0.79,0.94)
        }
        let h = dimensions.stemHeight, w = dimensions.stemWidth
        moldLathe(root, profile: [(0.015,0.003),(0.055,w*0.82),(h*0.27,w),
                                  (h*0.61,w*0.87),(h,w*0.96),(h+0.07,0.003)],
                   color: blendPigments(color, 0xFFE9D0, 0.64), depth: 0.84)
        let rw = dimensions.capWidth, rh = dimensions.capHeight
        let cap = SCNNode()
        cap.position.y = h
        cap.eulerAngles.z = kind == .velvetGill ? -0.17 : kind == .parasol ? 0.08 : 0
        root.addChildNode(cap)
        let profile: [(Float, Float)]
        switch kind {
        case .morel: profile = [(0,0.16),(0.07,0.79),(0.23,0.98),(0.48,0.88),(0.70,0.67),(0.90,0.36),(1,0.003)]
        case .puffball: profile = [(-0.16,0.16),(0.02,0.74),(0.24,1),(0.52,0.99),(0.76,0.81),(0.92,0.52),(1,0.003)]
        case .velvetGill: profile = [(-0.48,0.18),(-0.37,0.65),(-0.20,1),(0.34,0.94),(0.86,0.70),(1,0.003)]
        default: profile = [(-0.18,0.16),(-0.08,0.86),(0.12,1),(0.45,0.85),(0.81,0.52),(1,0.003)]
        }
        moldLathe(cap, profile: profile.map { ($0.0 * rh, max(0.002, $0.1 * rw)) }, color: 0xFFFFFF, depth: 0.85) { y, _ in
            if y < 0 { return kind == .lanterncap ? 0xFFD777 : 0xE6C6B8 }
            return blendPigments(color, 0xFFF0D2, 0.06 + max(0,y / rh) * 0.28)
        }
        switch kind {
        case .morel:
            for i in 0..<25 {
                let tier = i % 4
                let y: Float = 0.18 + Float(tier) * 0.185
                let level = y / rh
                let upper = profile.firstIndex { $0.0 > level } ?? (profile.count - 1)
                let (y0, r0) = profile[upper - 1], (y1, r1) = profile[upper]
                let spread = rw * (r0 + (r1 - r0) * (level - y0) / (y1 - y0))
                let a = Float(i) * 2.39996
                let pocket = oval(cap, 0x88704E, (spread+0.003)*cos(a),y,(spread+0.003)*0.85*sin(a),
                                  0.087,0.078,0.019)
                pocket.eulerAngles.y = .pi / 2 - a
            }
        case .lanterncap, .velvetGill, .parasol:
            for i in 0..<12 {
                let a = Float(i) * .pi / 6
                let tip: SIMD3<Float> = [cos(a)*rw*0.91,-0.034,sin(a)*rw*0.77]
                beam(cap, kind == .lanterncap ? 0xFFE8A3 : 0xB58592,
                     [tip.x*0.32,-0.115,tip.z*0.35], tip, kind == .parasol ? 0.016 : 0.024)
            }
        default:
            for i in 0..<15 {
                let a = Float(i) * 2.39996, b = 0.26 + Float(i % 5) * 0.13
                let r = rw * sqrt(1 - b*b)
                oval(cap, 0xF6E8D5, cos(a)*r,b*rh,sin(a)*r*0.85,0.044,0.039,0.041)
            }
        }
        if kind == .puffball {
            placeMoldFace(kind, on: root, eyes: [0,0.79,0.669], scale: 0.90)
        } else {
            placeMoldFace(kind, on: root, eyes: [0,h*0.57,w*0.80], scale: w * 1.91)
        }
    }

    private func foxgloveMold(_ root: SCNNode) {
        let stem: [SIMD3<Float>] = [[-0.48,0.04,-0.10],[-0.30,0.65,-0.11],[-0.07,1.28,-0.14],
                                     [0.23,1.68,-0.10],[0.48,1.82,-0.06]]
        moldTube(root, points: stem, radius: { 0.087 - $0 * 0.061 }, tint: { _ in 0x698B65 })
        for (x, y, angle): (Float, Float, Float) in [(-0.63,0.18,0.40),(-0.18,0.24,-0.39),(-0.60,0.58,-0.53)] {
            oval(root, 0x77A86F, x,y,-0.04, 0.34,0.079,0.19).eulerAngles.z = angle
        }
        let petals: [(SIMD3<Float>, Float, Float)] = [
            ([0.25,0.53,0.12],0.45,-0.18),([-0.38,0.97,0.02],0.26,0.32),
            ([0.43,1.17,0.01],0.27,-0.38),([0.60,1.47,-0.03],0.19,-0.39)
        ]
        for (i, (origin, size, lean)) in petals.enumerated() {
            let bell = SCNNode()
            bell.simdPosition = origin
            bell.eulerAngles.z = lean
            root.addChildNode(bell)
            let profile: [(Float, Float)] = [(-0.38,0.15),(-0.40,0.48),(-0.38,0.82),(-0.25,0.99),(0.01,1),
                                            (0.32,0.84),(0.69,0.47),(1,0.03)]
            let color: UInt32 = i.isMultiple(of: 2) ? 0xC879B8 : 0xDB91BD
            moldLathe(bell, profile: profile.map { ($0.0 * size, $0.1 * size) }, color: color, depth: 0.89)
            oval(bell,0x865888,0,-size*0.341,size*0.12,size*0.67,size*0.085,size*0.65)
            let arm: SIMD3<Float> = [origin.x*0.45-0.15,origin.y+size*1.09,-0.12]
            beam(root, 0x78956B, arm, origin + [0,size*0.93,0], 0.040)
            if i == 0 {
                placeMoldFace(.foxglove, on: bell, eyes: [0,0.036,0.383], scale: 0.78)
            }
        }
    }

    private func coffeeMold(_ root: SCNNode) {
        let clay: UInt32 = 0xC48470
        let profile: [(Float, Float)] = [(0.01,0.006),(0.025,0.44),(0.08,0.57),(0.24,0.64),
                                        (0.57,0.71),(0.90,0.74),(1.09,0.75),(1.13,0.72),
                                        (1.09,0.65),(0.91,0.64),(0.56,0.62),(0.43,0.006)]
        moldLathe(root, profile: profile, color: clay, depth: 0.93)
        let ring = hoop(root, 0xF7C7A6, 0.716, 0.044, 0,1.11,0)
        ring.scale.z = 0.93
        let handle = hoop(root, clay, 0.31, 0.096, 0.83,0.61,0)
        handle.eulerAngles.x = .pi / 2
        handle.scale.x = 0.86
        oval(root, 0x734631, 0,1.035,0, 0.651,0.017,0.606, gloss: true)
        for i in 0..<5 {
            let angle = Float(i) * 2.39996
            let spread = 0.12 + Float(i) * 0.05
            oval(root, 0xF6C78D, cos(angle)*spread,1.056,sin(angle)*spread, 0.092,0.009,0.053)
        }
        placeMoldFace(.coffee, on: root, eyes: [0,0.69,0.683], scale: 0.89)
        for _ in 0..<2 {
            let sprite = SCNPlane(width:0.52,height:0.74)
            sprite.firstMaterial = Self.coffeeSteam
            let wisp = SCNNode(geometry:sprite)
            wisp.name = MoldJoint.steam.rawValue
            wisp.constraints = [SCNBillboardConstraint()]
            wisp.categoryBitMask = 2
            wisp.castsShadow = false
            wisp.isHidden = true
            root.addChildNode(wisp)
        }
    }

    private static let coffeeSteam: SCNMaterial = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width:56,height:84)
        let texture = UIGraphicsImageRenderer(size:size,format:format).image { _ in
            let curl = UIBezierPath()
            curl.move(to:.init(x:27,y:76))
            curl.addCurve(to:.init(x:23,y:40),controlPoint1:.init(x:39,y:62),controlPoint2:.init(x:32,y:49))
            curl.addCurve(to:.init(x:30,y:10),controlPoint1:.init(x:12,y:28),controlPoint2:.init(x:15,y:19))
            curl.addQuadCurve(to:.init(x:32,y:40),controlPoint:.init(x:22,y:22))
            curl.addQuadCurve(to:.init(x:27,y:76),controlPoint:.init(x:46,y:56))
            curl.close()
            for (stroke, opacity): (CGFloat, CGFloat) in [(20,0.035),(14,0.062),(8,0.10),(4,0.13)] {
                pigment(0xE3F5FA,alpha:opacity).setStroke()
                curl.lineJoinStyle = .round
                curl.lineWidth = stroke
                curl.stroke()
            }
            pigment(0xFFF6E4,alpha:0.62).setFill()
            curl.fill()
        }
        let material = SCNMaterial()
        material.diffuse.contents = texture
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        return material
    }()

    private func fruitMold(_ kind: MoldKind, _ root: SCNNode) {
        let color = kind.entry.color
        switch kind {
        case .strawberry:
            moldLathe(root, profile: [(0.017,0.004),(0.07,0.26),(0.24,0.47),(0.50,0.64),(0.78,0.82),
                                      (1.05,0.81),(1.22,0.66),(1.30,0.32),(1.32,0.003)],
                       color: 0xFFFFFF, depth: 0.85) { y, angle in
                blendPigments(color,0x970709,(1-y/1.32)*(0.36+0.12*cos(angle*3)))
            }
            for (tier, ring): (Int, (Float, Float)) in [(0,(0.39,0.57)),(1,(0.68,0.755)),(2,(0.99,0.823)),(3,(1.19,0.70))] {
                for i in 0..<10 {
                    let a = Float(i) * .pi / 5 + Float(tier) * 0.27
                    if tier == 1 && sin(a) > 0.67 { continue }
                    let seed = oval(root, 0xFFDF9E, cos(a)*ring.1,ring.0,sin(a)*ring.1*0.85,
                                    0.027,0.050,0.019, gloss: true)
                    seed.eulerAngles.y = .pi / 2 - a
                    seed.eulerAngles.z = 0.30 * cos(a)
                }
            }
            for i in 0..<5 {
                let a = Float(i) * 2 * .pi / 5
                let leaf = oval(root, 0x6EA564, cos(a)*0.24,1.306,sin(a)*0.24, 0.34,0.071,0.12)
                leaf.eulerAngles.y = -a
            }
            beam(root, 0x558555, [0,1.28,0],[0.08,1.47,-0.03],0.056)
            placeMoldFace(kind, on: root, eyes: [0,0.73,0.663], scale: 0.90)
        case .orange:
            oval(root, color, 0,0.67,0, 0.74,0.65,0.67, gloss: true)
            beam(root, 0x90583E, [0,1.25,0],[0.07,1.48,0], 0.043)
            oval(root, 0x77A961, -0.24,1.36,0.03, 0.31,0.058,0.12).eulerAngles.z = 0.30
            for i in 0..<13 {
                let a = Float(i) * 2.39996
                oval(root, 0xF8BF63, cos(a)*0.48,1.10+Float(i%3)*0.043,sin(a)*0.43, 0.031,0.018,0.028)
            }
            placeMoldFace(kind, on: root, eyes: [0,0.72,0.644], scale: 0.87)
        default:
            let body = oval(root, color, 0,0.77,0, 0.55,0.73,0.50, gloss: true)
            body.eulerAngles.z = -0.23
            oval(root, 0x687942, 0.36,1.17,0.31, 0.16,0.14,0.048)
            oval(root, 0xD77C66, 0.37,1.17,0.347, 0.117,0.092,0.037, gloss: true)
            placeMoldFace(kind, on: root, eyes: [-0.01,0.74,0.485], scale: 0.79)
        }
    }

    private func stoneMold(_ kind: MoldKind, _ root: SCNNode) {
        let lava = kind == .magma
        let scoria = kind == .scoria
        let color = kind.entry.color
        let stone: UInt32 = lava ? 0x534055 : scoria ? 0x634E58 : color
        if lava {
            oval(root, 0xFF9A54, 0,0.63,0, 0.78,0.62,0.64, gloss: true, glow: true)
        }
        let stones: [(SIMD3<Float>, SIMD3<Float>, Float)]
        if scoria {
            stones = [([0,0.67,0.03],[0.77,0.65,0.56],0.28),
                      ([-0.59,0.39,-0.01],[0.29,0.38,0.42],-0.35),
                      ([0.51,0.31,0.13],[0.31,0.28,0.39],0.67)]
        } else if kind == .redOchre {
            stones = [([0,0.30,-0.05],[0.95,0.29,0.68],0.19),
                      ([0.04,0.64,0.07],[0.76,0.29,0.53],-0.05),
                      ([-0.16,0.92,-0.03],[0.58,0.21,0.41],0.34)]
        } else {
            stones = [
                ([-0.05,0.62,-0.10],[0.65,0.57,0.54],0.57),
                ([-0.58,0.40,0.14],[0.36,0.38,0.43],-0.24),
                ([0.51,0.48,0.08],[0.38,0.43,0.39],0.54),
                ([-0.26,0.97,-0.16],[0.40,0.39,0.39],-0.20),
                ([0.40,0.88,-0.18],[0.27,0.42,0.37],0.73)
            ]
        }
        for (i, (position, size, angle)) in stones.enumerated() {
            let tint = blendPigments(stone, kind == .redOchre ? 0xD97647 : 0xE1D0D2, Float(i%3)*0.12)
            rock(root, tint, position.x,position.y,position.z,size.x,size.y,size.z,turn:angle)
        }
        if lava {
            let seams: [[SIMD3<Float>]] = [
                [[-0.57,0.24,0.48],[-0.37,0.47,0.53],[-0.43,0.72,0.47],[-0.21,0.94,0.46]],
                [[0.26,0.19,0.48],[0.35,0.38,0.56],[0.57,0.48,0.44],[0.69,0.69,0.33]]
            ]
            for points in seams {
                moldTube(root, points: points, radius: { 0.019 + 0.035 * sin(.pi * $0) }, tint: { _ in 0xFFAA57 }, glow: true)
            }
        }
        if scoria || kind == .redOchre {
            let pit: UInt32 = scoria ? 0x453945 : 0x8F503E
            for (x, y, z, r): (Float, Float, Float, Float) in [
                (-0.40,0.93,0.34,0.12),(0.18,1.03,0.22,0.10),(-0.64,0.55,0.45,0.11),
                (0.61,0.55,0.43,0.079),(0.39,0.81,0.34,0.105),(-0.29,0.27,0.44,0.072)
            ] {
                oval(root, pit, x,y,z, r,r*0.85,0.042)
            }
        }
        let eyeDepth: Float = lava ? 0.64 : scoria || kind == .redOchre ? 0.58 : 0.483
        placeMoldFace(kind, on: root, eyes: [0.015,0.69,eyeDepth], scale: 0.88)
    }

    private func projectionMold(_ kind: MoldKind, _ root: SCNNode) {
        let hologram = kind == .hologram
        let color = kind.entry.color
        let center: SIMD3<Float> = [0,0.85,0]
        if hologram {
            node(SCNCylinder(radius: 0.53,height: 0.17), 0x4C6185, at: .init(0,0.12,0), on: root)
            hoop(root, 0x71E5ED, 0.40, 0.033, 0,0.207,0, glow: true)
        }
        for i in 0..<9 {
            let y = Float(i) / 8
            let radius = sin(.pi * (0.16 + y * 0.80)) * (hologram ? 0.59 : 0.71)
            let hue = blendPigments(color, hologram ? 0xAABFFC : 0xEAAFAF, y * 0.65)
            if hologram {
                let scan = hoop(root, hue, CGFloat(radius), 0.040, 0,0.34 + y*1.17,0, glow: true)
                scan.scale.z = 0.74
            } else {
                let trace = (0...28).map { step -> SIMD3<Float> in
                    let t = Float(step) / 28
                    let x = (t - 0.5) * 2 * radius
                    let wave = sin(t * 6 + y * 7) * 0.055
                    return center + [x,(y - 0.5) * 1.17 + wave,0.23 * sin(t * .pi)]
                }
                moldTube(root, points: trace, radius: { 0.022 + 0.035 * sin(.pi * $0) }, tint: { _ in hue }, glow: true)
            }
        }
        placeMoldFace(kind, on: root, eyes: [0,0.87,hologram ? 0.405 : 0.274], scale: 0.90)
    }

    private func jewelMold(_ kind: MoldKind, _ root: SCNNode) {
        let color = kind.entry.color
        let glass = kind == .glass
        let sun = kind == .sunstone
        let cuts = glass || sun ? 8 : 6
        let stages: [(y: Float, radius: Float)]
        if glass {
            stages = [(0.014,0.43),(0.15,0.60),(0.88,0.72),(1.29,0.46),(1.37,0.37)]
        } else if sun {
            stages = [(0.017,0.33),(0.32,0.82),(0.64,0.92),(0.88,0.76),(1.04,0.53)]
        } else {
            stages = [(0.014,0.20),(0.26,0.54),(0.72,0.77),(1.39,0.48),(1.58,0.031)]
        }
        var gem = ScenicMesh()
        func point(_ row: Int, _ side: Int) -> SIMD3<Float> {
            let a = (Float(side) + 0.5) * 2 * .pi / Float(cuts)
            let ring = stages[row]
            let drift: Float = glass ? 0 : sun ? 0.04 * ring.y : 0.23 * ring.y
            let depth: Float = sun ? 0.77 : 0.84
            return [cos(a)*ring.radius + drift,ring.y,sin(a)*ring.radius*depth]
        }
        for side in 0..<cuts {
            for row in 0..<stages.count-1 {
                let a = point(row,side), b = point(row+1,side), c = point(row,side+1), d = point(row+1,side+1)
                let normal = simd_normalize(simd_cross(b-a,c-a))
                let k = UInt32(gem.vertices.count)
                let tint = blendPigments(color, glass ? 0xC6F2FF : side.isMultiple(of: 2) ? 0xF88A8B : 0xFFDDA0,
                                         0.18 + Float((side + row) % 4) * 0.13)
                for p in [a,b,c,d] { gem.vertex(p, normal: normal, u: 0, v: 0, color: tint) }
                gem.quad(k,k+1,k+2,k+3)
            }
            let a = point(stages.count-1,side), b = point(stages.count-1,side+1)
            let k = UInt32(gem.vertices.count)
            let topY = stages[stages.count-1].y
            let top: SIMD3<Float> = [topY * (glass ? 0 : sun ? 0.04 : 0.23),topY,0]
            for p in [top,b,a] {
                gem.vertex(p,normal:[0,1,0],u:0,v:1,color:blendPigments(color,0xF9FEF3,0.45))
            }
            gem.indices += [k,k+1,k+2]
        }
        node(gem.geometry(), 0xFFFFFF, on: root, gloss: true)
        if glass {
            beam(root, 0xE0FEF6, [-0.41,0.89,0.50],[-0.27,1.17,0.405],0.022)
            beam(root, 0xE0FEF6, [-0.32,0.85,0.547],[-0.17,1.15,0.432],0.013)
        } else {
            let tint: UInt32 = kind == .sunstone ? 0xFFF095 : 0xFFB68D
            for i in 0..<6 {
                let a = Float(i)*2.39996
                let y: Float = sun ? 0.36 + Float(i % 3) * 0.19 : 0.41 + Float(i % 3) * 0.30
                let x = cos(a) * 0.38 + (sun ? 0.016 : 0.14)
                oval(root, tint, x,y,sun ? 0.60 : 0.53,0.045,0.064,0.021,glow:true)
            }
        }
        placeMoldFace(kind, on: root, eyes: [glass ? 0 : sun ? 0.03 : 0.15,sun ? 0.62 : 0.76,glass ? 0.575 : sun ? 0.651 : 0.614],
                      scale: 0.94)
    }

    private func shellMold(_ kind: MoldKind, _ root: SCNNode) {
        let color = kind.entry.color
        switch kind {
        case .ammonite:
            oval(root, 0xB77B67, 0,0.79,-0.02, 0.77,0.69,0.38, gloss: true)
            let coil = (0...78).map { i -> SIMD3<Float> in
                let t = Float(i) / 78, a = t * .pi * 4.45 - 0.45
                let radius = 0.09 + t*0.63
                return [cos(a)*radius,0.83+sin(a)*radius,0.32-0.12*t]
            }
            moldTube(root, points: coil, radius: { 0.026 + 0.091*$0 }, tint: { _ in 0xE7C496 })
            oval(root, color, 0.41,0.29,0.23,0.43,0.29,0.33,gloss:true)
            placeMoldFace(kind, on: root, eyes: [0.42,0.40,0.545], scale: 0.66)
        case .bogPearl:
            moldLathe(root,profile:[(0.025,0.004),(0.081,0.51),(0.18,0.80),(0.30,0.90),
                                    (0.34,0.83),(0.28,0.71),(0.155,0.003)],color:0xFFFFFF,depth:0.72) { y, _ in
                blendPigments(0x705F91,0xB397BD,y*2.4)
            }
            let hinge = SCNNode()
            hinge.name = MoldJoint.shellLid.rawValue
            hinge.simdPosition = [0,0.32,-0.54]
            hinge.eulerAngles.x = -1.19
            root.addChildNode(hinge)
            let upper = SCNNode()
            upper.simdPosition = [0,0.015,0.54]
            hinge.addChildNode(upper)
            moldLathe(upper,profile:[(0,0.005),(0.012,0.77),(0.045,0.89),(0.14,0.82),
                                      (0.26,0.64),(0.37,0.34),(0.40,0.006)],color:0xFFFFFF,depth:0.72) { y, a in
                let shell = blendPigments(0x8571A8,0xD7AACC,y*1.4)
                return blendPigments(shell,0xF1C2D9,0.16*pow(0.5+0.5*cos(11*a),4))
            }
            let pearl = SCNNode()
            pearl.name = MoldJoint.pearl.rawValue
            pearl.simdPosition = [0,0.65,0.148]
            root.addChildNode(pearl)
            oval(pearl,0xEDD6EA,0,0,0,0.49,0.445,0.425,gloss:true)
            placeMoldFace(kind,on:pearl,eyes:[0,0.04,0.41],scale:0.78)
            for i in -3...3 {
                let x = Float(i)*0.21
                beam(root,0xB49DC8,[x*0.68,0.327,0.41],[x,0.305,0.55-abs(x)*0.19],0.019)
            }
        default:
            let profile: [(y: Float, radius: Float)] = [
                (0.025,0.015),(0.065,0.32),(0.17,0.54),(0.34,0.68),(0.55,0.76),(0.79,0.77),
                (1.00,0.71),(1.21,0.59),(1.40,0.43),(1.53,0.25),(1.57,0.016)
            ]
            let depth: Float = 0.90
            moldLathe(root,profile:profile,color:0xFFFFFF,depth:depth,gloss:false) { y, angle in
                let stripe = 0.5+0.5*sin(16*angle+2.7*y+0.46*sin(4*y))
                let fiber = pow(stripe,3)*0.42
                let patches = 0.11*(0.5+0.5*sin(4*angle-5*y))
                return blendPigments(0x593015,0xA86E43,fiber+patches+0.19*y)
            }
            for i in 0..<15 {
                let start = Float(i)*2*Float.pi/15
                let ribs = profile.dropFirst(2).dropLast().map { row -> SIMD3<Float> in
                    let angle = start+0.11*sin(row.y*2.8+start)
                    let radius = row.radius + 0.004
                    return [cos(angle)*radius,row.y,sin(angle)*radius*depth]
                }
                moldTube(root,points:ribs,radius:{ t in
                    0.007+0.007*sin(.pi*t)
                },tint:{ _ in i.isMultiple(of:3) ? 0xAA764C : 0x774829 },sides:5)
            }
            for (x,y,z): (Float,Float,Float) in [
                (-0.18,1.29,0.466),(0.036,1.36,0.414),(-0.055,1.16,0.543)
            ] {
                let pore = oval(root,0x482B1F,x,y,z,0.063,0.052,0.029)
                pore.eulerAngles.x = -0.48
                pore.eulerAngles.y = x*1.5
            }
            placeMoldFace(kind,on:root,eyes:[0,0.66,0.662],scale:0.91)
        }
    }
}
