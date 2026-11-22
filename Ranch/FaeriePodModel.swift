import SceneKit

/// Hinges use local +Z as the outward direction of each leaf.
final class FaeriePodModel {
    let root = SCNNode()
    let crown = SCNNode()
    private(set) var hinges: [SCNNode] = []
    private let art = RanchArt()
    private let gold: UInt32 = 0xF3B958

    init() {
        let shell = shellLeaf().flattenedClone()
        let collar = crownLeaf().flattenedClone()
        for index in 0..<6 {
            let bearing = Float(index) * .pi / 3 + 0.40
            let mount = SCNNode()
            mount.eulerAngles.y = bearing
            mount.position.y = -0.96
            root.addChildNode(mount)
            let hinge = shell.clone()
            mount.addChildNode(hinge)
            hinges.append(hinge)

            let scale = collar.clone()
            scale.eulerAngles.y = bearing
            crown.addChildNode(scale)
        }
        art.moldLathe(root, profile: [(-1.02,0.04),(-0.92,0.29),(-0.77,0.49),(-0.64,0.56),
                                      (-0.61,0.55),(-0.67,0.46),(-0.81,0.22),(-0.84,0.01)],
                      color: 0xF0AC4F)
        art.hoop(root, gold, 0.55, 0.020, 0,-0.635,0, glow:true)
        crown.position.y = 0.72
        root.addChildNode(crown)
        for side: Float in [-1,1] { crown.addChildNode(wing(side).flattenedClone()) }

        var curl: [SIMD3<Float>] = [[0,0.04,0],[-0.047,0.15,0],[-0.075,0.25,0]]
        for i in 0...30 {
            let t = Float(i)/30, angle = 3.48 - 6.95*t
            let r = 0.295 * (1 - 0.88*t)
            curl.append([0.175+r*cos(angle), 0.43+r*sin(angle), 0.05*t])
        }
        art.moldTube(crown, points:curl, radius:{ 0.072 - 0.050*$0 },
                     tint:{ blendPigments(0xB06A2D,0xFAD581,$0) })
        art.hoop(crown, gold, 0.145, 0.030, 0,0.08,0)
    }

    private func shellLeaf() -> SCNNode {
        let leaf = SCNNode()
        func point(_ t: Float, _ s: Float) -> SIMD3<Float> {
            let bulge = pow(max(0,sin(.pi*t)),0.76)
            let radius = 0.10 + 0.035*t + (0.91-0.29*t)*bulge
            let tip = 1 - 0.73*pow(t,12)
            let angle = s * 0.509*tip + (t-0.5)*0.45
            let relief = radius + 0.052*(1-s*s)*bulge
            return [sin(angle)*relief, 1.72*t, cos(angle)*relief]
        }
        skin(on:leaf, point:point) { t, s in
            let depth = 0.22 + 0.41*(1-abs(s)) + 0.16*sin(t*5)
            let mottling = 0.09*sin(27*t+8*s)*cos(22*s-12*t)
            return blendPigments(0x08383C,0x43B2A0,depth+mottling)
        }
        func lining(_ t: Float, _ s: Float) -> SIMD3<Float> {
            let p = point(t,s)
            return [p.x*0.955,p.y,p.z*0.955]
        }
        skin(on:leaf, inside:true, point:lining) { t,s in
            let folds = 0.17*cos(9*s+2*t) + 0.06*sin(28*t+6*s)
            return blendPigments(0x93421E,0xFFD779,0.22+0.43*t+folds)
        }
        for rib: Float in [-0.72,0,0.72] {
            vein(on:leaf,width:0.012) { t in
                var p = lining(0.06+0.90*t,rib*sin(.pi*t))
                p.z -= 0.009
                return p
            }
        }
        for edge: Float in [-1,1] {
            vein(on:leaf, width:0.020) { point($0,edge) }
            for tier in 0..<3 {
                let start = 0.19 + Float(tier)*0.19
                vein(on:leaf, width:0.010) { v in
                    point(start+0.15*v,edge*(0.05+0.87*v)) + [0,0,0.008]
                }
            }
        }
        vein(on:leaf, width:0.016) { point($0,0) + [0,0,0.008] }
        func bract(_ t: Float, _ s: Float) -> SIMD3<Float> {
            let p = point(0.04+0.29*t, s*(1-0.99*t))
            return [p.x,p.y,p.z+0.035+0.018*sin(.pi*t)]
        }
        skin(on:leaf,point:bract) { t,s in
            blendPigments(0x154A48,0xD6B76B,0.15+0.22*t+0.42*abs(s))
        }
        for edge: Float in [-1,1] { vein(on:leaf,width:0.014) { bract($0,edge) } }
        for (t,s,r): (Float,Float,Float) in [(0.55,-0.48,0.048),(0.29,0.53,0.031)] {
            pearl(on:leaf, at:point(t,s), size:r)
        }
        return leaf
    }

    private func crownLeaf() -> SCNNode {
        let leaf = SCNNode()
        func point(_ t: Float, _ s: Float) -> SIMD3<Float> {
            let r = 0.085 + 0.57*t + 0.082*sin(t * .pi)
            let a = s*(0.72-0.66*pow(t,1.5)) - 0.18*t
            return [r*sin(a),0.095-0.40*t+0.045*s*s,r*cos(a)]
        }
        skin(on:leaf, point:point) { t,s in
            blendPigments(0x10504A,0x97BA75,0.17+0.35*t+0.28*(1-abs(s)))
        }
        for s: Float in [-1,0,1] { vein(on:leaf, width:0.012) { point($0,s) } }
        return leaf
    }

    private func wing(_ side: Float) -> SCNNode {
        let blade = SCNNode()
        func point(_ t: Float, _ s: Float) -> SIMD3<Float> {
            let width = 0.37 * pow(max(0.0001,sin(.pi*t)),0.60) * (0.62+0.7*t)
            let x = 0.09 + 1.52*t
            let y = 0.075 + 0.35*t + 0.075*sin(.pi*1.8*t) + width*s
            let z = -0.035 - 0.22*t + 0.19*sin(.pi*t)*(1-s*s) + 0.34*width*s
            return [side*x,y,z]
        }
        skin(on:blade, opacity:0.86, point:point) { t,s in
            let pigment = blendPigments(0x8652B0,0xF79FC1,0.42+0.38*s+0.15*sin(t*6))
            return blendPigments(pigment,0xF9CA94,0.41*pow(abs(s),3))
        }
        for edge: Float in [-1,1] {
            vein(on:blade, width:0.019) { point($0,edge) }
            for i in 0..<4 {
                let start = 0.10+Float(i)*0.18
                vein(on:blade, width:0.008) { v in
                    point(start+0.21*v,edge*pow(v,1.4)) + [0,0,0.007]
                }
            }
        }
        vein(on:blade, width:0.014) { point($0,0)+[0,0,0.013] }
        pearl(on:blade, at:point(0.70,-0.43), size:0.050)
        pearl(on:blade, at:point(0.86,0.30), size:0.029)
        return blade
    }

    private func pearl(on root: SCNNode, at p: SIMD3<Float>, size: Float) {
        art.oval(root,0xB9F1EB,p.x,p.y,p.z+size*0.24,size,size*1.20,size*0.60,gloss:true)
        art.oval(root,0xFFF5DB,p.x-size*0.20,p.y+size*0.40,p.z+size*0.72,
                 size*0.26,size*0.30,size*0.17,gloss:true,glow:true)
    }

    private func vein(on root: SCNNode, width: Float, path: (Float) -> SIMD3<Float>) {
        let samples = (0...16).map { path(Float($0)/16) }
        art.moldTube(root, points:samples, radius:{ width*(0.62+0.38*sin(.pi*$0)) },
                     tint:{ blendPigments(0xCA873C,gold,0.52+0.45*sin(.pi*$0)) }, sides:6, glow:width > 0.015)
    }

    private func skin(on root: SCNNode, inside: Bool = false, opacity: CGFloat = 1,
                      point: (Float,Float) -> SIMD3<Float>, tint: (Float,Float) -> UInt32) {
        let rows = 24, columns = 12
        var mesh = ScenicMesh()
        mesh.painted = true
        for row in 0...rows {
            let t = Float(row)/Float(rows)
            for column in 0...columns {
                let s = 2*Float(column)/Float(columns)-1
                let across = point(t,min(1,s+0.005))-point(t,max(-1,s-0.005))
                let up = point(min(1,t+0.005),s)-point(max(0,t-0.005),s)
                let cross = simd_cross(across,up)
                let normal: SIMD3<Float> = simd_length_squared(cross) > 1e-14 ? simd_normalize(cross) : [0,0,1]
                mesh.vertex(point(t,s),normal:inside ? -normal : normal,u:(s+1)/2,v:t,color:tint(t,s))
                if row < rows && column < columns {
                    let i = UInt32(row*(columns+1)+column), stride = UInt32(columns+1)
                    if inside { mesh.quad(i,i+stride,i+1,i+stride+1) }
                    else { mesh.quad(i,i+1,i+stride,i+stride+1) }
                }
            }
        }
        let surface = SCNMaterial()
        surface.lightingModel = .blinn
        surface.diffuse.contents = UIColor.white
        surface.specular.contents = pigment(0xA39985)
        surface.shininess = 0.42
        surface.isDoubleSided = true
        surface.transparency = opacity
        let geo = mesh.geometry()
        geo.firstMaterial = surface
        root.addChildNode(SCNNode(geometry:geo))
    }
}
