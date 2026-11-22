import SceneKit

extension RanchArt {
    /// The identifying features stay attached to the jelly through every hop and squash.
    func signature(_ kind: MoldKind, on r: SCNNode) -> Bool {
        let white: UInt32 = 0xF5EBDD, dark: UInt32 = 0x37304D, violet: UInt32 = 0x754096
        switch kind {
        case .brineSkater:
            for side: Float in [-1,1] {
                for z: Float in [-0.31,0.31] {
                    let knee = SIMD3<Float>(side*0.89,0.46,z)
                    beam(r,0x7D4053,[side*0.52,0.36,z],knee,0.044)
                    beam(r,0xA44A59,knee,[side*1.14,0.08,z+0.09],0.034)
                    oval(r,0xA4DDDC,side*1.14,0.066,z+0.1,0.17,0.042,0.095,gloss:true)
                }
            }
        case .saltcube:
            for (x,y,z,w): (Float,Float,Float,CGFloat) in [(-0.31,1.19,0,0.51),(0.14,1.33,-0.12,0.63),(0.47,1.04,0,0.32)] {
                let cube = box(r,0xF9F3E4,x,y,z,w,w,w,bevel:0.035)
                cube.eulerAngles = .init(0.19,x*0.8,0.20)
                box(cube,0xCEDFE1,0,Float(w)*0.51,0,w*0.68,0.018,w*0.68)
            }
        case .scarletFan:
            for i in 0..<6 {
                let a = Float(i)*2.4, end = SIMD3<Float>(0.47*cos(a),1.54+0.16*sin(a),0.36*sin(a))
                beam(r,0x933445,[0,1.08,0],end,0.045)
                oval(r,0xC92D49,end.x,end.y,end.z,0.32,0.083,0.23)
            }
        case .tassel:
            for i in 0..<9 {
                let a = Float(i)*2.4
                let strand = oval(r,i%2 == 0 ? 0xF7CB80 : 0xE29378,cos(a)*0.28,1.45,sin(a)*0.23,0.10,0.41,0.096)
                strand.eulerAngles.z = 0.32*cos(a)
            }
            hoop(r,0x7D9B93,0.23,0.058,0,1.27,0)
        case .pompom:
            for i in 0..<15 {
                let a = Float(i)*2.4, y = 0.71+Float(i%3)*0.21
                if sin(a)>0.35 && y<1.08 { continue }
                oval(r,i%3 == 0 ? 0xF8B9CD : 0xDA82AA,0.65*cos(a),y,0.50*sin(a),0.29,0.29,0.26)
            }
            for side: Float in [-1,1] { oval(r,0xF6A4C2,side*0.40,1.36,-0.06,0.33,0.33,0.32) }
        case .loopback:
            for i in 0..<3 {
                let loop = hoop(r,i%2 == 0 ? 0x9BD9CE : 0xF9C48B,CGFloat(0.31-Float(i)*0.052),0.068,
                                Float(i-1)*0.24,1.39+Float(i)*0.10,-0.08)
                loop.eulerAngles = .init(1.36,0,Float(i-1)*0.35)
            }
        case .brinebell, .spindle:
            let crest = secretRelic(kind == .brinebell ? .saltern : .tuft, animated:true)
            crest.simdPosition = [0,1.04,-0.10]
            crest.simdScale = .init(repeating:0.65)
            r.addChildNode(crest)
        case .bellwether:
            for side: Float in [-1,1] {
                let ear = oval(r,0x6D9277,side*0.34,1.33,0,0.17,0.37,0.14)
                ear.eulerAngles.z = -side*0.33
                ear.name = SecretMoldPart.bellEars.rawValue
            }
            hoop(r,0xA5724C,0.62,0.047,0,0.37,0)
            oval(r,0xF1CD79,0,0.36,0.73,0.16,0.17,0.12,glow:true).name = SecretMoldPart.bell.rawValue
        case .nautilus,.inkveil,.hourglass,.reedpiper,.pillowmoon:
            let home: Habitat
            switch kind { case .nautilus: home = .forest; case .inkveil: home = .yurt; case .hourglass: home = .apartment; case .reedpiper: home = .space; default: home = .dream }
            let crown = secretRelic(home,animated:true)
            if kind == .nautilus { crown.name = SecretMoldPart.nautilusShell.rawValue }
            crown.simdScale = .init(repeating:kind == .nautilus ? 0.92 : 0.59)
            crown.simdPosition = [0,kind == .nautilus ? 0.70 : 1.08,-0.08]
            r.addChildNode(crown)
        case .kilnheart:
            for i in 0..<5 {
                let a = Float(i)*1.26
                rock(r,0x635161,cos(a)*0.51,0.96,sin(a)*0.40,0.25,0.26,0.22)
            }
            crystal(r,0xFFB454,0,1.04,0,0.63)
            oval(r,0xFFBD68,0,0.24,0.68,0.16,0.09,0.04,glow:true).name = SecretMoldPart.kilnEmber.rawValue
            for i in 0..<3 {
                let x = Float(i-1)*0.17
                let spark = oval(r,0xFFD67B,x,1.15+0.07*Float(i),0.16,0.056,0.081,0.049,glow:true)
                spark.name = SecretMoldPart.kilnSparks.rawValue
                spark.categoryBitMask = 2
                spark.castsShadow = false
                spark.opacity = 0
            }
        case .disaffected:
            for side: Float in [-1,1] {
                let x = side*0.31
                let frame = box(r,0x493052,x,0.76,0.735,0.55,0.34,0.104,bevel:0.045)
                let glass = box(r,0xAA62C9,x+side*0.016,0.76,0.797,0.46,0.25,0.075,bevel:0.032)
                frame.eulerAngles.y = side*0.22; glass.eulerAngles.y = side*0.22
                beam(r,0xDFB6E8,[x-0.14,0.82,0.855],[x-0.025,0.85,0.845],0.014)
                beam(r,violet,[side*0.51,0.80,0.64],[side*0.76,0.77,0],0.043)
            }
            beam(r,dark,[-0.11,0.78,0.73],[0.11,0.78,0.73],0.032)
        case .astronaut:
            oval(r,white,0,0.89,0,0.83,0.78,0.71)
            oval(r,0x637084,0,0.92,0.42,0.72,0.622,0.44)
            oval(r,0x273B54,0,0.94,0.48,0.66,0.54,0.416,gloss:true)
            oval(r,0x8ABECB,-0.32,1.22,0.77,0.20,0.053,0.045).eulerAngles.z = 0.39
            oval(r,0xE4E5D8,0,0.30,0.02,0.69,0.33,0.64)
            hoop(r,0xD99A60,0.65,0.07,0,0.49,0)
            box(r,0x768996,0,0.27,0.62,0.46,0.27,0.12)
            for side: Float in [-1,1] {
                oval(r,white,side*0.76,0.37,0.07,0.255,0.27,0.28)
                oval(r,0x9FACB6,side*0.81,0.24,0.22,0.18,0.12,0.19)
                box(r,white,side*0.35,0.80,-0.60,0.39,0.91,0.44)
                oval(r,side<0 ? 0x78D5C4 : 0xF4985A,side*0.11,0.28,0.70,0.052,0.047,0.027)
            }
        case .samurai:
            oval(r,0x643E50,0,1.03,-0.02,0.79,0.41,0.63)
            oval(r,0xB96952,0,1.02,0.08,0.90,0.11,0.70)
            for side: Float in [-1,1] {
                beam(r,0xE4B067,[0,1.06,0.62],[side*0.32,1.26,0.56],0.068)
                beam(r,0xF7CB82,[side*0.32,1.26,0.56],[side*0.52,1.66,0.41],0.047)
                for i in 0..<3 {
                    box(r,i%2==0 ? 0x944F48 : 0x724250,side*(0.73+Float(i)*0.024),0.85-Float(i)*0.14,0,0.25,0.18,0.72)
                }
            }
        case .sick:
            beam(r,white,[0.09,0.49,0.76],[0.62,0.69,0.80],0.047)
            oval(r,0xED7776,0.63,0.69,0.80,0.065,0.065,0.055)
            oval(r,0xB0D6E8,-0.21,1.23,0,0.39,0.17,0.30)
        case .dead,.zombie:
            for side: Float in [-1,1] {
                let x = side*0.28
                oval(r,kind.entry.color,x,0.74,0.68,0.15,0.16,0.093)
                beam(r,dark,[x-0.088,0.64,0.77],[x+0.088,0.82,0.77],0.028)
                beam(r,dark,[x-0.088,0.82,0.77],[x+0.088,0.64,0.77],0.028)
            }
            if kind == .zombie {
                beam(r,0x66586A,[-0.44,0.98,0.50],[0.02,1.18,0.29],0.024)
                for i in 0..<4 { let t = Float(i)*0.105; beam(r,white,[-0.44+t,1.04+t/2,0.51-t/2],[-0.35+t,0.96+t/2,0.52-t/2],0.019) }
            }
        case .bee:
            for i in 0..<3 {
                let stripe = hoop(r,0x55404B,CGFloat(0.75-Float(i)*0.068),0.055,0,0.32+Float(i)*0.29,0)
                stripe.scale.z = 0.91
            }
            for side: Float in [-1,1] {
                let wing = moldWingJoint(r,side:side,at:[side*0.25,1.02,-0.17])
                oval(wing,0xF5F0E4,side*0.23,0.21,0,0.29,0.42,0.094).eulerAngles.z = -side*0.62
            }
        case .hypno:
            for side: Float in [-1,1] {
                let x = side*0.29
                oval(r,white,x,0.78,0.68,0.21,0.21,0.055)
                let pivot = SCNNode()
                pivot.name = MoldJoint.spiral.rawValue
                pivot.simdPosition = [x,0.78,0.748]
                r.addChildNode(pivot)
                let trace = (0...45).map { i -> SIMD3<Float> in
                    let angle = Float(i)*0.255
                    let radius = Float(i)*0.00385
                    return [cos(angle)*radius,sin(angle)*radius,0]
                }
                moldTube(pivot,points:trace,radius:{ _ in 0.0145 },tint:{ _ in dark })
            }
        case .cryptid:
            for side: Float in [-1,1] {
                let x = side*0.29
                oval(r,0x493457,x,0.76,0.66,0.19,0.19,0.11)
                let a = SIMD3<Float>(x-0.07,0.69,0.78), b = SIMD3<Float>(x+0.085,0.74,0.78)
                beam(r,0xF7B9B8,a,b,0.026); beam(r,0xF7B9B8,b,[x-0.082,0.80,0.78],0.026)
                beam(r,0xF7B9B8,[x-0.082,0.80,0.78],[x+0.068,0.85,0.78],0.026)
                beam(r,0xFFD15A,[x,0.65,0.80],[x,0.89,0.80],0.018)
            }
        case .kingfisher,.mudskipper:
            for side: Float in [-1,1] {
                let wing = kind == .kingfisher ? moldWingJoint(r,side:side,at:[side*0.51,0.49,-0.06]) : r
                let position: SIMD3<Float> = kind == .kingfisher ? [side*0.22,-0.01,0] : [side*0.73,0.48,-0.06]
                oval(wing,kind.entry.color,position.x,position.y,position.z,0.31,0.11,0.39).eulerAngles.z = -side*0.28
            }
            if kind == .kingfisher {
                let bill = node(SCNCone(topRadius:0,bottomRadius:0.14,height:0.50),0xEEAD69,at:.init(0,0.55,0.84),on:r)
                bill.eulerAngles.x = .pi/2
                for i in 0..<3 { crystal(r,0x447A92,Float(i-1)*0.11,1.12,-0.1,0.35,lean:0.49) }
            } else { oval(r,0xB8CB96,0,1.11,-0.22,0.13,0.36,0.41) }
        case .flower,.duckweed:
            if kind == .flower {
                for i in 0..<7 {
                    let a = Float(i)*Float.pi*2/7
                    let petal = oval(r,0xDC76A6,sin(a)*0.70,0.78+cos(a)*0.64,-0.08,0.34,0.39,0.17)
                    petal.eulerAngles.z = -a
                }
            } else {
                for i in 0..<4 { let a = Float(i)*2.4
                    oval(r,0x86B967,0.32*cos(a),1.19,0.32*sin(a),0.29,0.064,0.20) }
            }
        case .polyp,.fenlight:
            for i in 0..<5 { let a = Float(i)*2.4, x = cos(a)*0.37, z = sin(a)*0.34
                let tip = SIMD3<Float>(x*1.44,1.31+0.3*abs(sin(a)),z*1.51)
                beam(r,kind.entry.color,[x,1.03,z],tip,kind == .polyp ? 0.066 : 0.033)
                oval(r,kind == .polyp ? 0xEFB791 : 0xDAF6AE,tip.x,tip.y,tip.z,0.10,0.13,0.10,glow:kind == .fenlight)
            }
        default: return false
        }
        return true
    }
}
