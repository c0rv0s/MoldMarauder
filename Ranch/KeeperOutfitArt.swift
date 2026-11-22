import SceneKit

extension RanchArt {
    @discardableResult
    func characterJoint(_ parent: SCNNode, _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
        let joint = SCNNode()
        joint.simdPosition = [x,y,z]
        parent.addChildNode(joint)
        return joint
    }

    func keeperBreathe(_ node: SCNNode, rise: CGFloat, duration: Double) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let up = SCNAction.moveBy(x: 0, y: rise, z: 0, duration: duration)
        up.timingMode = .easeInEaseOut
        node.runAction(.repeatForever(.sequence([up,up.reversed()])))
    }

    func characterSway(_ node: SCNNode, by angle: CGFloat, duration: Double) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let tilt = SCNAction.rotateBy(x: 0,y: 0,z: angle,duration: duration)
        tilt.timingMode = .easeInEaseOut
        node.runAction(.repeatForever(.sequence([tilt,tilt.reversed()])))
    }

    func characterLine(_ root: SCNNode, _ color: UInt32, _ points: [SIMD3<Float>], _ radius: Float) {
        moldTube(root, points: points, radius: { _ in radius }, tint: { _ in color }, sides: 8)
    }

    // A closed, ridged surface for a leaf, a plume or an ear.
    @discardableResult
    func characterLeaf(_ parent: SCNNode, base: SIMD3<Float>, length: Float, width: Float,
                       bend: Float, tint: UInt32, midrib: UInt32, angle: Float) -> SCNNode {
        let joint = characterJoint(parent,base.x,base.y,base.z)
        joint.eulerAngles.z = angle
        let surface = KeeperSculpt.surface(rows: 22, sides: 20) { a,t in
            let profile = max(0.008, pow(sin(.pi*t),0.76))
            let x = sin(a)
            return [x*width*profile, length*t,
                    bend*t*t + cos(a)*width*0.26*profile + abs(x)*width*0.18*profile]
        } color: { a,t in
            let rib = exp(-pow(sin(a)/0.10,2))*0.70
            return blendPigments(tint,midrib,0.18*t+rib)
        }
        node(surface,0xFFFFFF,on:joint)
        return joint
    }

    func characterSmile(_ face: SCNNode, _ tint: UInt32 = 0x593844, width: Float = 0.12) {
        let points: [SIMD3<Float>] = (0...12).map { i in
            let x = Float(i)/6-1
            return [x*width,0.056*x*x,0.014*(1-x*x)]
        }
        characterLine(face,tint,points,0.018)
    }

    func characterEyes(_ head: SCNNode, y: Float, z: Float, spread: Float, radius: Float = 0.091,
                       iris: UInt32 = 0x483549, cheeks: UInt32 = 0xEC9A8E) {
        for side: Float in [-1,1] {
            let eye = characterJoint(head,side*spread,y,z)
            eye.eulerAngles.y = side*0.20
            oval(eye,iris,0,0,0,radius,radius*1.18,radius*0.55,gloss:true)
            oval(eye,0xFFF3D9,-radius*0.29,radius*0.38,radius*0.50,radius*0.27,radius*0.32,radius*0.12)
            oval(head,cheeks,side*(spread+radius*0.55),y-radius*1.23,z-0.012,radius*0.79,radius*0.35,radius*0.32)
        }
    }

    func keeperCostume(_ outfit: KeeperOutfit, body: SCNNode, neck: SCNNode) {
        let cream: UInt32 = 0xFFF0D8
        if outfit == .santa {
            let cap = characterJoint(neck,0,0.83,-0.012)
            keeperForm(cap,cream,[[-0.068,0.48,0.39,0],[-0.043,0.558,0.451,0],
                                  [0.034,0.562,0.454,0],[0.082,0.53,0.43,0],
                                  [0.095,0.47,0.38,0]],roundness:0.58,detail:3)
            let tip: SIMD3<Float> = [0.44,0.40,-0.24]
            let cloth = KeeperSculpt.sweep([[0,0.02,0],[0,0.44,-0.03],[0.20,0.66,-0.12],tip],rows:40,sides:36) { t in
                [0.43,0.37] * pow(1-t,0.9) + 0.018
            }
            node(cloth,0xC53C47,on:cap)
            oval(cap,cream,tip.x,tip.y-0.03,tip.z,0.115,0.115,0.115)
            for side: Float in [-1,1] {
                oval(body,cream,side*0.16,1.25,0.16,0.21,0.085,0.15).eulerAngles.z = side*0.26
            }
            box(body,0x49343D,0,0.87,0,0.71,0.10,0.49,bevel:0.04)
            box(body,0xECB858,0,0.87,0.26,0.18,0.13,0.045,bevel:0.025)
            box(body,0x583B3D,0,0.87,0.284,0.10,0.065,0.016,bevel:0.008)
            for y: Float in [0.99,1.12] { oval(body,cream,0,y,0.25,0.032,0.032,0.029) }
            oval(body,0x965B48,0.12,1.10,-0.38,0.31,0.36,0.24)
            hoop(body,0xEBBB67,0.114,0.024,0.10,1.40,-0.36)
        } else {
            let pink: UInt32 = 0xFF66AE, cyan: UInt32 = 0x5FFAE3
            let arch = (0...20).map { i -> SIMD3<Float> in
                let a = Float(i)*Float.pi/20
                return [cos(a)*0.54,0.45+sin(a)*0.53,-0.02]
            }
            characterLine(neck,0x33283C,arch,0.058)
            characterLine(neck,pink,arch.map { $0+[0,0.029,0.039] },0.019)
            for side: Float in [-1,1] {
                let cup = oval(neck,0x3F3859,side*0.53,0.45,0,0.13,0.18,0.17)
                oval(cup,side < 0 ? pink : cyan,side*0.81,0,0,0.39,0.73,0.70,glow:true)
                box(body,side < 0 ? pink : cyan,side*0.15,1.04,0.258,0.055,0.42,0.035,bevel:0.016).eulerAngles.z = -side*0.38
            }
            for i in 0..<7 {
                let a = Float(i)*0.65
                let bead = oval(neck,i.isMultiple(of:2) ? pink : cyan,0.21*cos(a),0.003+0.032*abs(cos(a)),0.22+0.095*sin(a),0.046,0.047,0.047,glow:true)
                bead.castsShadow = false
            }
            let deck = box(body,0x312843,0,1.04,-0.43,0.47,0.36,0.07,bevel:0.04)
            for i in 0..<5 {
                let h = CGFloat([0.09,0.16,0.23,0.14,0.19][i])
                box(deck,i.isMultiple(of:2) ? cyan : pink,Float(i-2)*0.066,-0.11+Float(h/2),-0.046,0.039,h,0.018,bevel:0.007)
            }
        }
    }

    func keeperCharacter(_ character: KeeperOutfit, body: SCNNode, neck: SCNNode) {
        switch character {
        case .bee: brambleBee(body,neck)
        case .mummy: moonlitMummy(body,neck)
        case .banana: bananaBuddy(body)
        case .bokChoy: babyBokChoy(body)
        case .kitsune: lanternKitsune(body,neck)
        case .shaman: shaman(body,neck)
        case .cat: alleyCat(body,neck)
        case .bunny: punkBunny(body,neck)
        case .santa,.raver: break
        }
    }

    func characterLeg(_ character: KeeperOutfit, hip: SCNNode, knee: SCNNode, ankle: SCNNode) {
        let (cloth,trim,accent) = character.colors
        if character == .bee {
            oval(hip,trim,0,-0.10,0,0.075,0.14,0.072)
            oval(knee,trim,0,-0.10,0,0.065,0.13,0.062)
            oval(ankle,0xE7A249,0,-0.025,0.035,0.082,0.072,0.12)
            return
        }
        let booted = character == .cat || character == .bunny
        let leg = character == .bokChoy || character == .mummy ? cloth : trim
        let slim: Float = booted ? 0.74 : 1
        oval(hip,leg,0,-0.10,0,0.12*slim,0.19,0.13*slim,gloss:character == .bunny)
        oval(knee,leg,0,-0.12,0,0.107*slim,0.18,0.11*slim,gloss:character == .bunny)
        oval(ankle,booted ? accent : cloth,0,-0.012,0.073,0.148,0.105,0.194,gloss:character == .bunny)
        if booted {
            box(ankle,character == .bunny ? trim : 0xF8E8CC,0,-0.085,0.065,0.30,character == .bunny ? 0.09 : 0.063,0.40,bevel:0.031)
            for z: Float in [0.08,0.15] { box(ankle,character == .bunny ? 0xD9DCE3 : trim,0,0.066,z,0.16,0.025,0.04,bevel:0.012) }
            if character == .cat {
                oval(ankle,accent,0,0.07,0.0,0.12,0.11,0.13)
                for side: Float in [-1,1] {
                    box(ankle,trim,0,0.11,0.105,0.12,0.022,0.03,bevel:0.008).eulerAngles.z = side*0.5
                    oval(ankle,0xF6F1EA,side*0.115,0.06,0.0,0.012,0.035,0.035)
                }
            }
        } else if character == .mummy || character == .shaman {
            let wrap: UInt32 = character == .mummy ? 0xC7AD91 : 0x8C7B62
            for y: Float in [-0.06,-0.17] { oval(knee,wrap,0,y,0,0.114,0.042,0.117).eulerAngles.z = 0.14 }
        }
    }

    func characterArm(_ character: KeeperOutfit, arm: SCNNode, elbow: SCNNode, side: Float) {
        let (cloth,trim,accent) = character.colors
        if character == .cat || character == .bunny {
            let sleeve = character == .cat ? cloth : trim, gloss = character == .bunny
            let w: Float = gloss ? 0.8 : 1.15
            oval(arm,sleeve,side*0.03,-0.105,0,0.10*w,0.19,0.105*w,gloss:gloss)
            oval(elbow,sleeve,side*0.02,-0.10,0.014,0.085*w,0.15,0.09*w,gloss:gloss)
            oval(elbow,gloss ? accent : blendPigments(cloth,0xF6F1EA,0.12),side*0.02,-0.20,0.014,0.09*w,0.035,0.095*w)
            oval(elbow,gloss ? trim : accent,side*0.03,-0.255,0.03,0.095,0.085,0.10,gloss:gloss)
            return
        }
        let coat = [.shaman,.kitsune].contains(character)
        let sleeve = coat ? trim : cloth
        oval(arm,character == .shaman ? cloth : sleeve,side*0.042,-0.105,0,0.13,0.20,0.135)
        oval(elbow,coat ? cloth : sleeve,side*0.025,-0.11,0.014,0.105,0.16,0.12)
        if character == .shaman {
            oval(elbow,0x8C7B62,side*0.025,-0.17,0.014,0.098,0.035,0.11)
            oval(elbow,0x4A3A34,side*0.03,-0.23,0.03,0.09,0.08,0.095)
            if side < 0 { shamanStaff(elbow,jade:accent) }
        } else if character == .mummy {
            for y: Float in [-0.05,-0.14] { oval(arm,0xCEB99B,side*0.045,y,0,0.137,0.048,0.139).eulerAngles.z = side*0.27 }
        } else if character == .bee {
            oval(elbow,trim,side*0.02,-0.17,0,0.105,0.11,0.11)
        }
    }

    private func shamanStaff(_ hand: SCNNode, jade: UInt32) {
        let staff = characterJoint(hand,-0.02,-0.23,0.05)
        staff.eulerAngles.x = 0.55
        tendril(staff,0x5A4038,points:[[0,-0.66,0],[0.02,-0.25,0],[-0.01,0.20,0],[0.02,0.52,0],[0.10,0.66,0],[0.16,0.78,0],[0.10,0.88,0],[0.03,0.86,0]],
                radii:[0.020,0.025,0.025,0.027,0.028,0.024,0.018,0.008])
        let orb = oval(staff,jade,0.07,0.74,0,0.065,0.065,0.065,glow:true)
        orb.castsShadow = false
        keeperBreathe(orb,rise:0.02,duration:0.9)
        for (i,x) in [Float(0.0),0.05].enumerated() {
            characterLine(staff,0x8C7B62,[[x,0.62,0.01],[x,0.50,0.02]],0.005)
            characterLeaf(staff,base:[x,0.50,0.02],length:0.14,width:0.045,bend:0.01,
                          tint:i == 0 ? 0xEDE3CC : 0x7B5A44,midrib:0x3A2E2A,angle:.pi)
        }
    }
}
