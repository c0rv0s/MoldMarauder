import SceneKit
import UIKit
import simd

func pigment(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
    UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

struct HabitatPalette {
    let background: UInt32
    let water: UInt32
    let ground: UInt32
    let fringe: UInt32
    let cliff: UInt32
    let path: UInt32
    let flora: [UInt32]
    let accent: UInt32

    init(_ background: UInt32, _ water: UInt32, _ ground: UInt32, _ fringe: UInt32, _ cliff: UInt32,
         _ path: UInt32, _ flora: [UInt32], _ accent: UInt32) {
        self.background = background
        self.water = water
        self.ground = ground
        self.fringe = fringe
        self.cliff = cliff
        self.path = path
        self.flora = flora
        self.accent = accent
    }
}

extension Habitat {
    var palette: HabitatPalette {
        switch self {
        case .cave: .init(0x716481, 0x46738A, 0x607574, 0x89958B, 0x796984, 0xAF9189, [0xB989C6, 0xC77890, 0x66AB9B], 0xB7DED1)
        case .forest: .init(0xC19C9F, 0x55838C, 0x5C766B, 0x929471, 0x976A77, 0xC09278, [0xBC6078, 0xCA846E, 0x56847A], 0xA6E5D3)
        case .yurt: .init(0x7592BC, 0x93CED9, 0x96BF65, 0xD6DD91, 0x956E77, 0xEDD4A1, [0xFFC967, 0xECA6AC, 0x78B96F], 0xFFF1AB)
        case .apartment: .init(0x362D67, 0x776BAC, 0xA8AACA, 0xDAD6DE, 0x5C5579, 0xDDBAA2, [0xE394AC, 0x8BCE98, 0xE4B283], 0xFFB975)
        case .yacht: .init(0x2C8BC2, 0x54CDE4, 0xDDB18F, 0xFFF2D8, 0x5985A9, 0xF2D1A2, [0xF48598, 0x6CDCBD, 0xFFF3AE], 0x82ECED)
        case .space: .init(0x181738, 0x302958, 0xA5A5CA, 0xD5DAFF, 0x524980, 0xC6B4D7, [0xB597FF, 0x67BED5, 0xF6ACDA], 0x8FEAFF)
        case .dream: .init(0x5B4C9A, 0xA492DC, 0xCEB9E5, 0xF8D9F0, 0x8A79B7, 0xF7DBE3, [0xFAAED8, 0xF9DFA5, 0xA7F0E4], 0xFFE7A9)
        case .saltern: .init(0x85C2E1,0x91B4CB,0xE5E8EA,0xFCF5E7,0xA4B4C3,0xF7E7CF,[0xB92843,0xD74655,0x8F3142],0xBA4C64)
        case .tuft: .init(0x9CA7D5,0xA5C7CD,0xE1B0BF,0xFFCBAF,0xB89BC4,0xE9D19B,[0xF0A2C8,0x9BCDD3,0xE5B77E],0xCEE0B3)
        case .rift: .init(0x1E173D, 0x4B326E, 0x9774BA, 0xF9B9EF, 0x582D70, 0xD6A3CA, [0xF588CF, 0xBC8DF7, 0xFD957E], 0xFF91DD)
        }
    }
}

final class RanchArt {
    private var materials: [UInt64: SCNMaterial] = [:]
    var foliageMaterials: [String: SCNMaterial] = [:]
    var stoneMaterials: [UInt32: SCNMaterial] = [:]
    var gelMaterials: [UInt32: SCNMaterial] = [:]
    static let rockTemplates = (0..<4).map(carvedRock)
    let sphere: SCNSphere = {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 20
        return sphere
    }()

    func material(_ color: UInt32, gloss: Bool = false, glow: Bool = false) -> SCNMaterial {
        let key = UInt64(color) | (gloss ? 1 << 32 : 0) | (glow ? 1 << 33 : 0)
        if let material = materials[key] { return material }
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = pigment(color)
        material.specular.contents = UIColor(white: gloss ? 0.54 : 0.13, alpha: 1)
        material.shininess = gloss ? 0.37 : 0.085
        if glow { material.emission.contents = pigment(color); material.emission.intensity = 0.32 }
        materials[key] = material
        return material
    }

    @discardableResult
    func node(_ geometry: SCNGeometry, _ color: UInt32, at: SCNVector3 = .init(),
              on root: SCNNode, gloss: Bool = false, glow: Bool = false) -> SCNNode {
        geometry.firstMaterial = material(color, gloss: gloss, glow: glow)
        let node = SCNNode(geometry: geometry)
        node.position = at
        root.addChildNode(node)
        return node
    }

    @discardableResult
    func oval(_ root: SCNNode, _ color: UInt32, _ x: Float, _ y: Float, _ z: Float,
              _ sx: Float, _ sy: Float, _ sz: Float, gloss: Bool = false, glow: Bool = false) -> SCNNode {
        let oval = node(sphere.copy() as! SCNGeometry, color, at: SCNVector3(x, y, z), on: root, gloss: gloss, glow: glow)
        oval.scale = SCNVector3(sx, sy, sz)
        return oval
    }

    @discardableResult
    func box(_ root: SCNNode, _ color: UInt32, _ x: Float, _ y: Float, _ z: Float,
             _ width: CGFloat, _ height: CGFloat, _ depth: CGFloat, bevel: CGFloat = 0.08) -> SCNNode {
        node(SCNBox(width: width, height: height, length: depth, chamferRadius: bevel), color,
             at: .init(x, y, z), on: root)
    }

    @discardableResult
    func rock(_ root: SCNNode, _ color: UInt32, _ x: Float, _ y: Float, _ z: Float,
              _ sx: Float, _ sy: Float, _ sz: Float, turn: Float = 0) -> SCNNode {
        let variant = Int(abs(x*7.9 + y*3.7 + z*8.3)) % Self.rockTemplates.count
        let mesh = Self.rockTemplates[variant].copy() as! SCNGeometry
        let rock = node(mesh, color, at: .init(x, y, z), on: root)
        mesh.firstMaterial = stratifiedStone(color)
        rock.scale = .init(sx, sy, sz)
        rock.eulerAngles = .init(0.07, turn, 0.08)
        return rock
    }

    @discardableResult
    func beam(_ root: SCNNode, _ color: UInt32, _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ radius: CGFloat) -> SCNNode {
        let beam = node(SCNCylinder(radius: radius, height: CGFloat(simd_distance(a, b))), color, on: root)
        beam.simdPosition = (a + b) / 2
        beam.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(b - a))
        return beam
    }

    @discardableResult
    func hoop(_ root: SCNNode, _ color: UInt32, _ radius: CGFloat, _ pipe: CGFloat,
              _ x: Float, _ y: Float, _ z: Float, glow: Bool = false) -> SCNNode {
        let torus = SCNTorus(ringRadius: radius, pipeRadius: pipe)
        torus.ringSegmentCount = 32
        torus.pipeSegmentCount = 6
        return node(torus, color, at: .init(x, y, z), on: root, glow: glow)
    }

    func crystal(_ root: SCNNode, _ color: UInt32, _ x: Float, _ y: Float, _ z: Float, _ height: Float, lean: Float = 0, width: Float = 1) {
        var facets = ScenicMesh()
        let sides = 6
        let rings: [(y: Float, radius: Float)] = [(0,0.14),(0.14,0.20),(0.70,0.165),(1,0.005)]
        func point(_ ring: Int, _ side: Int) -> SIMD3<Float> {
            let theta = Float(side) * 2 * .pi / Float(sides)
            let (level, radius) = rings[ring]
            let bevel: Float = ring == 2 ? 0.07*cos(theta+0.5) : 0
            return [cos(theta)*radius+level*level*0.075,level+bevel,sin(theta)*radius]
        }
        for side in 0..<sides {
            let lit = (cos(Float(side)*1.05+0.8)+1)*0.5
            for row in 0..<rings.count-1 {
                let bottom = point(row,side), across = point(row,side+1), upper = point(row+1,side)
                let normal = simd_normalize(simd_cross(upper-bottom,across-bottom))
                let index = UInt32(facets.vertices.count)
                for (column,level) in [(side,row),(side,row+1),(side+1,row),(side+1,row+1)] {
                    let mixed = blendPigments(color,level == 0 ? 0x514F85 : 0xFFF5DE,
                                              level == 0 ? 0.42 : 0.06 + lit*0.35 + Float(level)*0.085)
                    facets.vertex(point(level,column),normal:normal,u:Float(column-side),v:rings[level].y,color:mixed)
                }
                facets.quad(index,index+1,index+2,index+3)
            }
        }
        let gem = node(facets.geometry(),0xFFFFFF,at:.init(x,y,z),on:root,gloss:true)
        gem.eulerAngles.z = lean
        gem.simdScale = [height * width, height, height * width]
    }

    func mushroom(_ root: SCNNode, _ color: UInt32, _ x: Float, _ z: Float, _ size: Float) {
        tendril(root,0xEFD7BF,points:[[x,0,z],[x-size*0.037,size*0.21,z],[x+size*0.020,size*0.51,z],
                                        [x+size*0.12,size*0.75,z]],
                radii:[size*0.178,size*0.143,size*0.104,size*0.145])
        oval(root,0xD88DB1,x+size*0.10,size*0.67,z,size*0.536,size*0.091,size*0.48)
        oval(root,0xFFE7CA,x+size*0.10,size*0.70,z,size*0.545,size*0.087,size*0.48)
        let cap = oval(root,color,x+size*0.12,size*0.80,z,size*0.57,size*0.34,size*0.51,gloss:true)
        cap.geometry?.firstMaterial = gelPigment(color)
        for (dx, dy, dz, scale): (Float, Float, Float, Float) in [
            (-0.17, 1.04, 0.13, 0.105), (0.25, 1.095, 0.10, 0.08), (0.03, 0.99, 0.33, 0.08), (0.24, 1.10, -0.07, 0.05)
        ] {
            oval(root, 0xFFEEE1, x + size * dx, size * dy, z + size * dz, size * scale, size * 0.03, size * scale)
        }
    }

    func tree(_ root: SCNNode, _ color: UInt32, _ x: Float, _ z: Float, _ size: Float) {
        let grove = SCNNode()
        grove.simdPosition = [x,0,z]
        grove.simdScale = .init(repeating:size)
        root.addChildNode(grove)
        let bark = blendPigments(0x97717E,color,0.14)
        tendril(grove,bark,points:[[0,0,0],[-0.18,0.45,0.08],[-0.21,0.91,0.08],[-0.03,1.45,0.00],
                                   [0.25,2.04,-0.12],[0.31,2.68,-0.19]],
                radii:[0.235,0.181,0.146,0.121,0.085,0.023])
        var outer = ScenicMesh()
        for i in 0..<4 {
            let angle = Float(i)*1.57 + 0.20
            let end = SIMD3<Float>(cos(angle)*(0.96+Float(i%2)*0.23),2.32+Float(i%3)*0.21,sin(angle)*0.90)
            let from = SIMD3<Float>(-0.13,1.03+Float(i%2)*0.39,0.045)
            let elbow: SIMD3<Float> = [end.x*0.57,1.77,end.z*0.46]
            tendril(grove,bark,points:[from,(from+elbow)*0.5,elbow,(elbow+end)*0.5,end],
                    radii:[0.113,0.086,0.064,0.044,0.013])
            let bottom = blendPigments(color,0x4A4D97,0.22)
            let bright = blendPigments(color,0xFEE6D3,0.24)
            foliate(grove,bottom,center:end+[0,0.045,0],size:[0.77,0.53,0.71],variant:i)
            foliate(grove,color,center:end+[0.13,0.32,-0.10],size:[0.72,0.48,0.64],variant:i+1)
            foliate(grove,bright,center:end+[0.05,0.48,-0.19],size:[0.53,0.33,0.47],variant:i)
            for j in 0..<19 {
                let turn = Float(j)*2.399 + angle
                let spread = 0.39+Float(j%4)*0.102
                let offset = SIMD3<Float>(cos(turn)*spread,Float(j%4)*0.105+0.24,sin(turn)*spread)
                let leaves = blendPigments(color,j.isMultiple(of:2) ? 0xFFF8E2 : 0x5755A1,0.18)
                outer.canopyLeaf(at:end+offset,angle:turn,length:0.43+Float(j%4)*0.062,width:0.10,tint:leaves)
            }
        }
        foliate(grove,color,center:[0.31,2.91,-0.23],size:[0.89,0.69,0.82],variant:3)
        foliate(grove,blendPigments(color,0xFBEADA,0.30),center:[0.36,3.25,-0.23],size:[0.72,0.46,0.64],variant:1)
        let leaves = SCNNode(geometry:outer.geometry())
        let leafMaterial = SCNMaterial()
        leafMaterial.lightingModel = .lambert
        leafMaterial.diffuse.contents = UIColor.white
        leafMaterial.isDoubleSided = true
        leaves.geometry?.firstMaterial = leafMaterial
        leaves.castsShadow = false
        grove.addChildNode(leaves)
    }
}
