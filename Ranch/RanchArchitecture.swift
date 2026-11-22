import SceneKit

struct FarmPalette {
    let wall, frame, roof, trim, lamp: UInt32

    init(_ wall: UInt32, _ frame: UInt32, _ roof: UInt32, _ trim: UInt32, _ lamp: UInt32) {
        self.wall = wall
        self.frame = frame
        self.roof = roof
        self.trim = trim
        self.lamp = lamp
    }
}

extension Habitat {
    var farmPalette: FarmPalette {
        switch self {
        case .cave:      FarmPalette(0xEBC99A, 0x784C38, 0x478878, 0xDEA653, 0xFFDB7D)
        case .forest:    FarmPalette(0xE8AA8C, 0x9B5948, 0xE47868, 0xFFF0BE, 0x85ECD4)
        case .yurt:      FarmPalette(0xE4C996, 0x655061, 0xA85C9D, 0xA1D7A5, 0x82FFE3)
        case .apartment: FarmPalette(0xEDCC8F, 0xA96844, 0x349C9A, 0xE5AB47, 0xFFF0AF)
        case .yacht:     FarmPalette(0x796A74, 0x403A4B, 0x5A5264, 0xD58059, 0xFFAC54)
        case .space:     FarmPalette(0xCAB08A, 0x66554C, 0xAB955C, 0x718F72, 0xD9EE93)
        case .dream:     FarmPalette(0xE6CBE6, 0x9377A3, 0x9C9CDD, 0xF3D595, 0xFFECB3)
        case .saltern:   FarmPalette(0xF3EADB,0x913449,0xD4475B,0xB5D7DE,0xFFE6A8)
        case .tuft:      FarmPalette(0xF2C9AD,0x80577B,0xD682AE,0xA8DAC6,0xFFE399)
        case .rift:      FarmPalette(0x8976A6, 0x403958, 0x684C92, 0x8DE5D8, 0xB6FFF0)
        }
    }
}

extension RanchArt {
    @discardableResult
    func farmDrum(_ parent: SCNNode, _ color: UInt32, at p: SIMD3<Float>, base: Float, top: Float,
                  height: Float, sides: Int = 10, lit: Bool = false) -> SCNNode {
        let drum = SCNCone(topRadius: CGFloat(top), bottomRadius: CGFloat(base), height: CGFloat(height))
        drum.radialSegmentCount = sides
        return node(drum, color, at: .init(p.x,p.y,p.z), on: parent, glow: lit)
    }

    /// Sized from the eaves up so towers, wings and gateways can share local roof construction.
    func farmRoof(_ habitat: Habitat, width: Float, depth: Float, rise: Float, at foot: SIMD3<Float>) -> SCNNode {
        let roof = SCNNode(), p = habitat.farmPalette
        switch habitat {
        case .cave:
            // Overlapping courses flare out towards the eaves like an acorn cap.
            for course in 0..<3 {
                let i = Float(course)
                let ring = farmDrum(roof, blendPigments(p.roof,p.frame,i*0.12),
                                    at:[0,0.15+i*0.25,0],base:0.54-i*0.15,top:0.32-i*0.15,height:0.34,sides:8)
                ring.eulerAngles.y = .pi/8
            }
            farmDrum(roof,p.trim,at:[0,0.88,0],base:0.045,top:0.027,height:0.20)
            oval(roof,p.lamp,0,0.99,0,0.054,0.09,0.054,glow:true)
        case .forest:
            oval(roof,0xDC927B,0,0.16,-0.02,0.47,0.23,0.44)
            var shell = ScenicMesh()
            func fold(_ rib: Int, _ course: Int) -> SIMD3<Float> {
                let a = (Float(rib)/16-0.5)*2.95, t = Float(course)/5
                let ridge: Float = rib.isMultiple(of:2) ? 0.095 : -0.015
                return [sin(a)*0.55*t, 0.11+0.46*sin(t * .pi)+t*(0.24+ridge),
                        -0.48+t*(0.50+cos(a)*0.47+ridge*0.38)]
            }
            for rib in 0..<16 {
                for course in 0..<5 {
                    let a = fold(rib,course), b = fold(rib+1,course)
                    let c = fold(rib,course+1), d = fold(rib+1,course+1)
                    let normal = simd_normalize(simd_cross(c-a,d-c))
                    let first = UInt32(shell.vertices.count)
                    for point in [a,c,b,d] { shell.vertex(point,normal:normal,u:0,v:0) }
                    shell.quad(first,first+1,first+2,first+3)
                    if rib.isMultiple(of:2) { beam(roof,p.trim,a,c,0.012) }
                }
                beam(roof,p.trim,fold(rib,5),fold(rib+1,5),0.020)
            }
            let shellNode = node(shell.geometry(),p.roof,on:roof)
            let nacre = material(p.roof,gloss:true).copy() as! SCNMaterial
            nacre.isDoubleSided = true
            shellNode.geometry?.firstMaterial = nacre
            oval(roof,p.lamp,0,0.66,-0.12,0.088,0.12,0.088,gloss:true)
        case .yurt:
            oval(roof,p.wall,0,0.16,0,0.48,0.19,0.47)
            oval(roof,p.roof,0,0.31,0,0.55,0.51,0.55)
            for i in 0..<7 {
                let a = Float(i)*2.39996, r: Float = i.isMultiple(of:2) ? 0.35 : 0.21
                let y = 0.31+0.51*sqrt(1-r*r/(0.55*0.55))
                oval(roof,i.isMultiple(of:2) ? p.trim : p.lamp,cos(a)*r,y,sin(a)*r,0.060,0.034,0.061,glow:true)
            }
            for side: Float in [-1,1] {
                beam(roof,p.trim,[side*0.46,0.19,0.13],[side*0.44,-0.26,0.13],0.017)
                oval(roof,p.lamp,side*0.44,-0.28,0.13,0.031,0.066,0.03,glow:true)
            }
        case .apartment:
            box(roof,p.wall,0,0.08,0,1,0.18,1)
            for x: Float in [-0.42,0.42] {
                for z: Float in [-0.42,0.42] { box(roof,p.trim,x,0.20,z,0.13,0.24,0.13) }
            }
            farmDrum(roof,p.trim,at:[0,0.22,0],base:0.35,top:0.35,height:0.16)
            oval(roof,p.roof,0,0.43,0,0.37,0.40,0.37,gloss:true)
            farmDrum(roof,p.trim,at:[0,0.82,0],base:0.085,top:0.012,height:0.34)
        case .yacht:
            for i in 0..<3 {
                let t = Float(i)
                let w = CGFloat(0.99-0.22*t), y = 0.12+t*0.20
                box(roof,p.roof,0,y,0,w,0.22,w,bevel:0.032)
                box(roof,p.lamp,0,y+0.115,0,w-0.045,0.035,w-0.045,bevel:0.009)
            }
            for x: Float in [-0.14,0.14] {
                farmDrum(roof,p.frame,at:[x,0.76,0],base:0.13,top:0.10,height:0.35,sides:6)
                farmDrum(roof,p.lamp,at:[x,0.94,0],base:0.077,top:0.077,height:0.028,sides:6,lit:true)
            }
        case .space:
            // Reed bundles make a steep hipped roof with a tied ridge.
            for i in 0..<10 {
                let x = -0.45+Float(i)*0.10
                for side: Float in [-1,1] {
                    let tip = SIMD3<Float>(x*0.79,0.91,0)
                    let foot = SIMD3<Float>(x,0.04+0.034*sin(Float(i)*2.3),side*0.48)
                    beam(roof,i.isMultiple(of:3) ? 0xC7B477 : p.roof,foot,tip,0.087)
                }
            }
            for x: Float in [-0.26,0.26] {
                for side: Float in [-1,1] { beam(roof,p.frame,[x,0.12,side*0.48],[x*0.79,0.95,0],0.028) }
            }
            beam(roof,p.trim,[-0.43,0.95,0],[0.43,0.95,0],0.045)
        case .dream:
            oval(roof,p.roof,0,0.33,0,0.43,0.42,0.43,gloss:true)
            for i in 0..<7 {
                let a = Float(i)*2 * .pi/7
                oval(roof,0xF2DFE9,cos(a)*0.35,0.13,sin(a)*0.35,0.18,0.19,0.18)
            }
            let orbit = hoop(roof,p.trim,0.22,0.030,0,0.74,0,glow:true)
            orbit.eulerAngles = .init(1.12,0,0.40)
            oval(roof,p.lamp,0.18,0.85,0.04,0.051,0.073,0.051,glow:true)
        case .saltern:
            for level in 0..<3 {
                let t = Float(level)
                let tile = box(roof,level == 2 ? p.roof : p.wall,0,0.12+t*0.19,0,
                               CGFloat(0.98-t*0.24),0.23,CGFloat(0.95-t*0.25),bevel:0.028)
                tile.eulerAngles.y = t*0.18
            }
            for i in 0..<5 {
                let a = Float(i)*2.4
                beam(roof,p.frame,[0,0.45,0],[0.3*cos(a),0.78,0.3*sin(a)],0.025)
                oval(roof,p.roof,0.3*cos(a),0.79,0.3*sin(a),0.21,0.055,0.18)
            }
        case .tuft:
            for i in 0..<5 {
                let t = Float(i)*0.25
                oval(roof,i%2 == 0 ? p.roof : p.trim,t*t*0.24,0.15+t*0.61,0,
                     0.54-t*0.47,0.21-t*0.09,0.51-t*0.46)
            }
            oval(roof,p.lamp,0.31,0.83,0,0.14,0.15,0.14)
            for i in 0..<10 {
                let a = Float(i)*0.6283
                oval(roof,p.trim,0.47*cos(a),0.06,0.45*sin(a),0.044,0.12,0.046)
            }
        case .rift:
            farmDrum(roof,p.frame,at:[0,0.08,0],base:0.51,top:0.46,height:0.16,sides:5)
            for i in 0..<3 {
                let x = Float(i-1)*0.23, h: Float = i == 1 ? 1.03 : 0.68
                let shard = farmDrum(roof,i == 1 ? p.roof : 0x936CBD,at:[x,h*0.48,0],
                                     base:0.24,top:0.014,height:h,sides:5)
                shard.eulerAngles.z = -x*1.02
                beam(roof,p.lamp,[x,0.12,0.18],[x*1.55,h*0.90,0.028],0.014)
            }
        }
        let fitted = roof.flattenedClone()
        fitted.simdPosition = foot
        fitted.simdScale = [width,rise,depth]
        return fitted
    }
}

extension RanchArt {
    func farmSupports(_ body: SCNNode, habitat: Habitat, size: TrailPoint, height h: Float, level: Int) {
        let p = habitat.farmPalette, x = size.x*0.46, z = size.y*0.40
        for side: Float in [-1,1] {
            let edge = side*x
            switch habitat {
            case .cave:
                for end in [-z,z] {
                    box(body,p.frame,edge,h/2,end,0.15,CGFloat(h),0.14)
                    beam(body,p.frame,[edge,h*0.63,end],[edge*0.76,h,end],0.062)
                }
                beam(body,p.frame,[edge,0.18,-z],[edge,h,z],0.060)
                beam(body,p.frame,[edge,0.18,z],[edge,h,-z],0.060)
                if level >= 4 {
                    beam(body,p.frame,[edge,h*0.94,z],[edge,h*0.94,z+0.24],0.048)
                    oval(body,p.lamp,edge,h*0.69,z+0.24,0.12,0.21,0.12,glow:true)
                    hoop(body,p.frame,0.12,0.024,edge,h*0.72,z+0.24)
                }
            case .forest:
                for end in [-z,z] {
                    let joint = SIMD3<Float>(edge*1.012,h*0.48,end)
                    beam(body,p.roof,[edge*0.96,0.05,end],joint,0.105)
                    for fork: Float in [-1,1] {
                        let tip = SIMD3<Float>(edge+fork*0.19,h*(fork < 0 ? 1.12 : 0.92),end+0.08)
                        beam(body,p.roof,joint,tip,0.069)
                        oval(body,p.trim,tip.x,tip.y,tip.z,0.085,0.11,0.085)
                    }
                }
                for i in 0...level {
                    let along = (Float(i)/Float(level)*2-1)*z
                    oval(body,p.trim,edge,h*0.38,along,0.098,0.12,0.15)
                }
            case .yurt:
                let vine: UInt32 = 0x547D58
                for end in [-z,z] {
                    var last = SIMD3<Float>(edge,0.04,end)
                    for i in 1...5 {
                        let t = Float(i)/5
                        let next = SIMD3<Float>(edge+cos(t*7)*0.08,t*h,end+sin(t*7)*0.11)
                        beam(body,vine,last,next,0.059)
                        let leaf = oval(body,p.trim,next.x,t*h,next.z+0.06,0.20,0.077,0.12)
                        leaf.eulerAngles.z = sin(t*7)*0.63
                        last = next
                    }
                    if level >= 3 { oval(body,p.lamp,edge,h*0.86,end+0.14,0.095,0.16,0.098,glow:true) }
                }
            case .apartment:
                for end in [-z,z] {
                    box(body,p.wall,edge,h*0.36,end,0.25,CGFloat(h*0.72),0.24)
                    box(body,p.trim,edge,h*0.74,end,0.31,0.13,0.29)
                    box(body,p.wall,edge,h*0.95,end,0.18,CGFloat(h*0.39),0.19)
                }
                for bay in 0..<(level+1) {
                    let along = (Float(bay)/Float(level)*2-1)*z
                    let tile = box(body,p.roof,edge*1.025,h*0.32,along,0.062,0.14,0.14,bevel:0.012)
                    tile.eulerAngles.x = .pi/4
                }
            case .yacht:
                for end in [-z,z] {
                    let pier = box(body,p.frame,edge*0.98,h*0.46,end,0.32,CGFloat(h),0.33,bevel:0.035)
                    pier.eulerAngles.z = -side*0.14
                    for y in [h*0.25,h*0.64] { box(body,p.trim,edge,y,end,0.35,0.087,0.36,bevel:0.020) }
                }
                for row in 0..<2 {
                    for i in 0..<level {
                        let along = (Float(i)+0.5)/Float(level)*2*z-z
                        let slab = box(body,p.frame,edge,h*(0.23+Float(row)*0.27),along,0.11,CGFloat(h*0.21),
                                       CGFloat(2*z/Float(level)-0.055),bevel:0.021)
                        slab.eulerAngles.x = 0.045*sin(Float(i+row))
                    }
                }
            case .space:
                for end in [-z,z] {
                    beam(body,p.frame,[edge,0,end],[edge,h*1.05,end],0.094)
                    for i in 0..<3 {
                        hoop(body,p.roof,0.098,0.020,edge,h*(0.62+0.052*Float(i)),end)
                    }
                }
                beam(body,p.frame,[edge,h*0.65,-z],[edge,h*0.65,z],0.068)
                for i in 0..<level {
                    let along = (Float(i)+0.5)/Float(level)*2*z-z
                    oval(body,0x79986B,edge,h*0.58,along,0.073,h*(0.19+0.045*sin(along*6)),0.11)
                }
            case .dream:
                for end in [-z,z] {
                    let foot = SIMD3<Float>(edge,0.09,end)
                    let mid = SIMD3<Float>(edge*0.91,h*0.52,end*0.93)
                    beam(body,p.trim,foot,mid,0.053)
                    beam(body,p.trim,mid,[edge,h,end],0.046)
                    oval(body,0xF5E5F2,edge,h,end,0.18,0.14,0.16)
                }
                for i in 0...level {
                    let t = Float(i)/Float(level), along = (2*t-1)*z
                    oval(body,p.lamp,edge,h*(0.72-0.25*sin(t * .pi)),along,0.060,0.083,0.060,glow:true)
                }
            case .saltern:
                for end in [-z,z] {
                    beam(body,p.frame,[edge,0,end],[edge,h,end],0.071)
                    for row in 0..<3 {
                        let t = Float(row)/3
                        let block = box(body,p.wall,edge,h*t+0.09,end,0.22,CGFloat(h*0.25),0.27,bevel:0.026)
                        block.eulerAngles.y = 0.14*Float(row)
                    }
                }
            case .tuft:
                for i in 0...level {
                    let along = (2*Float(i)/Float(level)-1)*z
                    let y = h*(0.75-0.19*cos(along*2))
                    beam(body,p.roof,[edge,h,along],[edge,y,along],0.037)
                    oval(body,i%2 == 0 ? p.trim : p.lamp,edge,y,along,0.092,0.13,0.092)
                }
            case .rift:
                for end in [-z,z] {
                    let splinter = farmDrum(body,p.roof,at:[edge,h*0.48,end],base:0.24,top:0.015,height:h*1.13,sides:4)
                    splinter.eulerAngles.z = -side*0.18
                    beam(body,p.lamp,[edge*0.99,0.13,end+0.14],[edge+side*0.10,h*0.95,end+0.025],0.027)
                }
                let elbow = SIMD3<Float>(edge,h*0.45,0)
                beam(body,p.trim,[edge,h*0.76,-z],elbow,0.046)
                beam(body,p.trim,elbow,[edge,h*0.84,z],0.039)
            }
        }
    }
}
