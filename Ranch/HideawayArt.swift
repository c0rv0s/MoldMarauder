import SceneKit

extension RanchArt {
    func concealedEntrance(_ home: Habitat) -> SCNNode {
        let root = SCNNode(), secret = home.secret
        let stone = blendPigments(secret.stone,home.planetColors.grass,0.24)
        let rim = blendPigments(stone,secret.ground,0.26)
        // The threshold faces +z. Keep the approach clear and the silhouette low.
        let dark = blendPigments(stone,0x211A2A,0.83)
        switch home {
        case .cave,.forest,.apartment:
            rock(root,stone,-0.20,0.42,-0.63,1.06,0.86,0.64,turn:0.19)
            rock(root,rim,-0.70,0.26,-0.20,0.53,0.53,0.49,turn:-0.42)
            rock(root,stone,0.72,0.31,-0.34,0.45,0.63,0.53,turn:0.58)
            oval(root,dark,0,0.29,0.08,0.44,0.36,0.07)
            if home == .cave {
                tendril(root,0x70543C,points:[[-1.0,0.04,0.35],[-0.62,0.44,0.27],[-0.43,0.87,-0.07],[0.06,1.02,-0.25],[0.62,0.85,-0.38]],radii:[0.18,0.16,0.13,0.10,0.055])
                tendril(root,0x876B46,points:[[0.92,0.02,0.37],[0.61,0.42,0.23],[0.49,0.74,-0.04],[-0.05,0.96,-0.19]],radii:[0.13,0.12,0.10,0.06])
            } else if home == .forest {
                let shell=secretRelic(home); shell.simdScale = .init(repeating:0.72)
                shell.simdPosition=[-0.65,0.21,0.19]; shell.eulerAngles.z = -0.40; root.addChildNode(shell)
            } else {
                let ring=hoop(root,0xBB986D,0.46,0.048,0.18,0.34,0.12)
                ring.eulerAngles = .init(1.25,0.19,0.25)
            }
        case .yurt:
            for x:Float in [-0.62,0.58] {
                beam(root,0xACA49A,[x,0,-0.23],[x*0.82,0.79,-0.31],0.15)
            }
            oval(root,dark,0,0.28,-0.43,0.67,0.45,0.12)
            oval(root,0xC7B6AC,-0.09,0.78,-0.32,1.13,0.18,0.72)
            oval(root,0x756482,-0.09,0.90,-0.34,1.19,0.32,0.79)
            for i in 0..<6 {
                let a = Float(i)*0.51
                beam(root,0xD4C4A6,[-0.12,0.61,-0.31],[-0.09+0.97*cos(a),0.75,-0.33+0.62*sin(a)],0.032)
            }
        case .yacht:
            rock(root,stone,0,0.24,-0.69,1.14,0.69,0.69)
            oval(root,dark,0,0.33,0,0.54,0.46,0.11)
            for i in 0...6 {
                let a=Float(i)*Float.pi/6
                let brick=box(root,i%2 == 0 ? rim : 0x886257,cos(a)*0.59,0.19+sin(a)*0.60,-0.02,0.28,0.33,0.47,bevel:0.044)
                brick.eulerAngles.z=a
            }
            oval(root,0xDA8855,-0.12,0.15,0.07,0.17,0.08,0.052,glow:true)
        case .space:
            rock(root,stone,0.14,0.20,-0.71,0.98,0.49,0.61)
            for side:Float in [-1,1] {
                for j in 0..<5 {
                    let x=side*(0.47+Float(j)*0.12)
                    beam(root,0x888757,[x,0,0.15],[x-side*0.36,0.84,-0.35],0.051)
                }
                beam(root,0x7A6B4C,[side*0.64,0,0.11],[side*0.50,0.81,-0.33],0.077)
            }
            box(root,0x997F55,0,0.76,-0.22,1.57,0.12,0.39).eulerAngles.z=0.12
        case .dream:
            rock(root,stone,0,0.19,-0.64,1.08,0.54,0.68)
            for side:Float in [-1,1] {
                beam(root,0x8F766B,[side*0.73,0.21,-0.10],[0,0.92,-0.32],0.105)
                beam(root,0x927D73,[side*0.61,0,-0.11],[side*0.61,0.42,-0.16],0.072)
            }
            oval(root,0xE7C893,0.18,0.61,-0.12,0.12,0.13,0.038)
            oval(root,stone,0.22,0.65,-0.085,0.11,0.12,0.031)
        case .saltern:
            for (x,h): (Float,Float) in [(-0.78,0.69),(-0.48,0.98),(0.52,0.82),(0.80,0.52)] {
                farmDrum(root,stone,at:[x,h/2,-0.35],base:0.21,top:0.19,height:h,sides:6)
                farmDrum(root,dark,at:[x,h+0.004,-0.35],base:0.105,top:0.105,height:0.018,sides:6)
            }
            box(root,rim,0,0.68,-0.53,1.55,0.29,0.90,bevel:0.06)
        case .tuft:
            let spool=secretRelic(home); spool.simdScale = .init(repeating:1.13)
            spool.simdPosition=[-0.08,0.36,-0.94]; spool.eulerAngles.x = .pi/2; root.addChildNode(spool)
            oval(root,dark,-0.08,0.39,0.33,0.24,0.25,0.035)
            tendril(root,0xC993A9,points:[[-1.05,0.06,0.42],[-0.71,0.12,0.15],[-0.76,0.18,-0.30],[-0.53,0.39,-0.46],[-0.32,0.52,-0.52]],radii:[0.052,0.055,0.055,0.055,0.055])
        case .rift:
            rock(root,stone,0,0.25,-0.69,0.98,0.56,0.52)
            crystal(root,0x796E98,-0.55,0.02,-0.23,1.28,lean:0.40,width:1.65)
            crystal(root,0x655B85,0.58,0.02,-0.28,1.47,lean:-0.45,width:1.48)
            beam(root,0x93CACA,[-0.25,0.12,-0.21],[0.12,0.67,-0.24],0.021)
        }
        return root.flattenedClone()
    }

    func hideawayDoor(_ home: Habitat) -> SCNNode {
        let s = home.secret, r = SCNNode()
        oval(r,0x302C3A,0,0.54,0,0.74,0.68,0.24)
        for i in 0...6 {
            let a = Float(i) * .pi / 6
            let arch = box(r,blendPigments(s.stone,0xF8DEBA,0.13*abs(cos(a))),cos(a)*0.79,sin(a)*0.99+0.10,0,0.39,0.52,0.63,bevel:0.13)
            arch.eulerAngles.z = a
        }
        let emblem = secretRelic(home)
        emblem.simdScale = .init(repeating:0.48); emblem.simdPosition = [0.13,1.08,0.03]
        r.addChildNode(emblem)
        for i in 0..<3 {
            let x = Float(i-1)*0.24
            oval(r,s.light,x,0.13+0.06*cos(x*5),0.29,0.035,0.055,0.04,glow:true)
        }
        return r.flattenedClone()
    }

    /// The entrance carries a small version of the landmark inside.
    func secretRelic(_ home: Habitat, animated: Bool = false) -> SCNNode {
        let r = SCNNode(), s = home.secret
        func pivot(_ part: SecretMoldPart, at position: SIMD3<Float>) -> SCNNode {
            guard animated else { return r }
            let joint = SCNNode()
            joint.name = part.rawValue
            joint.simdPosition = position
            r.addChildNode(joint)
            return joint
        }
        switch home {
        case .saltern:
            for i in 0..<5 {
                let x = Float(i-2)*0.24, h = 1.34-abs(x)*1.60
                let pipe = pivot(.saltPipes,at:[0,0,0])
                box(pipe,s.stone,x,h*0.5,0,0.20,CGFloat(h),0.25,bevel:0.028)
                box(pipe,s.light,x,h,0,0.19,0.055,0.24)
            }
        case .tuft:
            let spindle = pivot(.bobbin,at:[0,0,0])
            farmDrum(spindle,s.ground,at:[0,0.60,0],base:0.24,top:0.23,height:1.1)
            for i in 0..<8 {
                hoop(spindle,i%2 == 0 ? s.light : s.stone,CGFloat(0.33+0.09*cos(Float(i)*0.90)),0.081,0,0.24+Float(i)*0.091,0)
            }
            for y: Float in [0.12,1.06] { farmDrum(spindle,s.stone,at:[0,y,0],base:0.47,top:0.47,height:0.14) }
        case .cave:
            for i in 0..<3 {
                let x = Float(i-1)*0.44, h = 1.25-abs(x)*0.60
                beam(r,0x685B46,[0,0,0],[x,h,0],0.085)
                beam(r,0x748265,[x,h,0],[x+0.18,h+0.12,0.08],0.052)
                let bell = node(SCNCone(topRadius:0.08,bottomRadius:0.23,height:0.31),s.light,at:.init(x+0.18,h-0.07,0.08),on:r,glow:true)
                oval(bell,0xFFF2BF,0,-0.17,0,0.055,0.07,0.055,glow:true)
            }
        case .forest:
            let center: SIMD3<Float> = [0,0.67,0]
            for i in 0..<18 {
                let a = Float(i)*0.43, radius = 0.055+Float(i)*0.037
                let p = center + SIMD3<Float>(cos(a)*radius,sin(a)*radius,Float(i)*0.011)
                let size = 0.11+radius*0.39
                oval(r,i%3==0 ? 0xFFF0CA : 0xE5AA87,p.x,p.y,p.z,size,size,size*0.66)
            }
        case .yurt:
            for i in 0..<3 {
                let x = Float(i-1)*0.43, h = 1.22-abs(x)
                let cap = pivot(.inkCaps,at:[x,0,0])
                let stemX = animated ? 0 : x
                beam(cap,0xB7B7A4,[stemX,0,0],[stemX,h,0],0.095)
                oval(cap,0x56527C,stemX,h,0,0.59,0.28,0.52)
                for j in 0..<6 {
                    let a = Float(j)*1.047
                    oval(cap,s.light,stemX+cos(a)*0.43,h-0.11,sin(a)*0.38,0.055,0.085,0.055,glow:true)
                }
            }
        case .apartment:
            let metal: UInt32 = 0xBD854C
            beam(r,metal,[0,0,0],[0,1.12,0],0.10)
            for i in 0..<2 {
                let ring = hoop(r,metal,CGFloat(0.65+Double(i)*0.24),0.045,0,1.06,0)
                ring.eulerAngles = .init(0.65+Float(i)*0.68,0,Float(i)*0.63)
                if animated { ring.name = SecretMoldPart.hourglassRings.rawValue }
            }
            let orb = oval(r,s.light,0,1.07,0,0.31,0.31,0.31,glow:true)
            if animated { orb.name = SecretMoldPart.hourglassOrb.rawValue }
            oval(r,0xFAE7C7,0.70,1.20,0,0.12,0.12,0.12,glow:true)
        case .dream:
            let gold: UInt32 = 0xEFCC90
            beam(r,gold,[-0.62,0,0],[-0.62,1.78,0],0.045)
            beam(r,gold,[-0.62,1.78,0],[0.81,1.78,0],0.045)
            for i in 0..<3 {
                let x=Float(i)*0.49-0.27, h=Float(i%2)*0.24+0.71
                let charm = pivot(.moonCharms,at:[x,1.78,0])
                let offset: SIMD2<Float> = animated ? [x,1.78] : .zero
                let charmX = x-offset.x, top = 1.78-offset.y, middle = h-offset.y
                beam(charm,gold,[charmX,top,0],[charmX,middle+0.20,0],0.016)
                if i == 1 {
                    for j in 0..<9 {
                        let t=Float(j)*0.43+1.20, size=0.08+0.09*sin(Float(j)*0.39)
                        oval(charm,s.light,charmX+cos(t)*0.27,middle+sin(t)*0.27,0,size,size,size*0.67,glow:true)
                    }
                } else {
                    crystal(charm,s.light,charmX,middle-0.11,0,0.35)
                }
            }
        case .yacht:
            box(r,s.stone,0,0.57,0,1.24,1.14,0.88,bevel:0.23)
            oval(r,0x4B3543,0,0.43,0.43,0.43,0.38,0.10)
            oval(r,s.light,0,0.37,0.51,0.33,0.26,0.06,glow:true)
            for i in -1...1 { beam(r,0x6F5961,[Float(i)*0.15,0.16,0.60],[Float(i)*0.15,0.66,0.57],0.034) }
            box(r,0x695460,0.25,1.39,-0.12,0.46,0.72,0.48)
            box(r,0x866065,0.25,1.76,-0.12,0.59,0.15,0.61)
        case .rift:
            for i in 0..<5 {
                let x = sin(Float(i)*2.4)*0.55, z = cos(Float(i)*2.4)*0.42
                crystal(r,i%2==0 ? s.light : 0xB28EF5,x,0,z,1.55-Float(i)*0.17,lean:x*0.65)
            }
        case .space:
            for i in 0..<7 {
                let x = Float(i-3)*0.16, h = 1.45-abs(x)*1.3
                let reed = pivot(.reeds,at:[x,0,0])
                let stalkX = animated ? 0 : x
                beam(reed,i%2==0 ? 0xACC78B : 0x81986B,[stalkX,0,0],[stalkX+0.12,h,0],0.065)
                oval(reed,s.light,stalkX+0.12,h,0,0.09,0.18,0.09,glow:true)
            }
            beam(r,0xA7784F,[-0.57,0.44,0.08],[0.60,0.48,0.08],0.057)
        }
        return animated ? r : r.flattenedClone()
    }

    func sporeCache(open: Bool) -> SCNNode {
        let r = SCNNode()
        for i in 0..<5 {
            let a = Float(i)*2.4, x = cos(a)*0.38, z = sin(a)*0.32
            let lobe = oval(r,open ? 0xA77F54 : 0xCB9859,x*(open ? 1.4:1),0.31,z*(open ? 1.4:1),0.34,open ? 0.22:0.45,0.32)
            lobe.eulerAngles.z = -x
        }
        if !open {
            for i in 0..<7 {
                let a = Float(i)*2.4
                oval(r,0xFFE396,cos(a)*0.37,0.73+sin(Float(i))*0.12,sin(a)*0.31,0.14,0.17,0.14,glow:true)
            }
        }
        let flat = r.flattenedClone(); flat.name = "cache"; return flat
    }
}
