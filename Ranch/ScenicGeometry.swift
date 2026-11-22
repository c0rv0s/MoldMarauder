import SceneKit
import UIKit
import simd

func blendPigments(_ first: UInt32, _ second: UInt32, _ amount: Float) -> UInt32 {
    let t = max(0,min(amount,1))
    func channel(_ shift: UInt32) -> UInt32 {
        let a = Float((first >> shift) & 255), b = Float((second >> shift) & 255)
        return UInt32((a + (b-a)*t).rounded()) << shift
    }
    return channel(16) | channel(8) | channel(0)
}

private func vertexColor(_ hex: UInt32) -> SIMD4<Float> {
    .init(Float((hex >> 16) & 255)/255, Float((hex >> 8) & 255)/255, Float(hex & 255)/255, 1)
}

struct ScenicMesh {
    var painted = false
    private static let paint = (0...255).map { channel -> Float in
        let c = Float(channel)/255
        let linear = c <= 0.04045 ? c/12.92 : pow((c+0.055)/1.055,2.4)
        return c*0.27+linear*0.73
    }
    var vertices: [SCNVector3] = []
    var normals: [SCNVector3] = []
    var uv: [CGPoint] = []
    var colors: [SIMD4<Float>] = []
    var indices: [UInt32] = []

    mutating func vertex(_ point: SIMD3<Float>, normal: SIMD3<Float>, u: Float, v: Float, color: UInt32? = nil) {
        vertices.append(.init(point.x,point.y,point.z))
        normals.append(.init(normal.x,normal.y,normal.z))
        uv.append(.init(x:CGFloat(u),y:CGFloat(v)))
        if let color {
            if painted {
                colors.append([Self.paint[Int(color>>16&255)],Self.paint[Int(color>>8&255)],Self.paint[Int(color&255)],1])
            } else { colors.append(vertexColor(color)) }
        }
    }

    mutating func quad(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) {
        indices += [a,b,c,c,b,d]
    }

    func geometry() -> SCNGeometry {
        var sources: [SCNGeometrySource] = [.init(vertices: vertices), .init(normals: normals),
                                            .init(textureCoordinates: uv)]
        if !colors.isEmpty {
            sources.append(.init(data: colors.withUnsafeBytes { Data($0) },semantic:.color,
                                 vectorCount:colors.count,usesFloatComponents:true,componentsPerVector:4,
                                 bytesPerComponent:MemoryLayout<Float>.size,dataOffset:0,
                                 dataStride:MemoryLayout<SIMD4<Float>>.stride))
        }
        return SCNGeometry(sources:sources,elements:[.init(indices:indices,primitiveType:.triangles)])
    }
}

extension RanchArt {
    static func carvedRock(variant: Int) -> SCNGeometry {
        let sides = 20, rows = 15
        let phase = Float(variant) * 1.57
        func point(_ theta: Float, _ latitude: Float) -> SIMD3<Float> {
            let s = sin(latitude), c = max(0.003,cos(latitude))
            let shape = pow(c,0.67) * (1 - s*0.09)
            let rings = 0.021 * sin(s*19 + theta*1.55)
            let lobe = 1 + sin(theta*3+phase+s*1.6)*0.082 + cos(theta*5-2*s)*0.035 + rings
            let bend = sin(s*2.6+phase)*0.12 + s*0.14
            let y = s + sin(theta*2.0 + s*3.0+phase) * 0.07*c
            return [cos(theta)*shape*lobe+bend,y,sin(theta)*shape*lobe+cos(s*3.7+phase)*0.094]
        }
        var mesh = ScenicMesh()
        for row in 0...rows {
            let v = Float(row) / Float(rows)
            let latitude = (v-0.5) * .pi
            for column in 0...sides {
                let u = Float(column)/Float(sides), theta = u * .pi*2
                let at = point(theta,latitude)
                let vertical = point(theta,min(1.5707,latitude+0.004)) - point(theta,max(-1.5707,latitude-0.004))
                let horizontal = point(theta+0.004,latitude) - point(theta-0.004,latitude)
                let product = simd_cross(vertical,horizontal)
                let normal = simd_length_squared(product) > 0.000000001 ? simd_normalize(product) : [0, v < 0.5 ? -1 : 1, 0]
                mesh.vertex(at,normal:normal,u:u,v:(at.y+1)*0.5)
                if row < rows && column < sides {
                    let i = UInt32(row*(sides+1)+column), stride = UInt32(sides+1)
                    mesh.quad(i,i+stride,i+1,i+stride+1)
                }
            }
        }
        return mesh.geometry()
    }

    func stratifiedStone(_ tone: UInt32) -> SCNMaterial {
        if let cached = stoneMaterials[tone] { return cached }
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.specular.contents = pigment(0x746A8D)
        material.shininess = 0.075
        material.diffuse.contents = stonePigment(tone)
        material.diffuse.wrapS = .repeat
        material.diffuse.mipFilter = .linear
        stoneMaterials[tone] = material
        return material
    }

    private func stonePigment(_ tone: UInt32) -> UIImage {
        let rect = CGRect(x: 0, y: 0, width: 384, height: 384)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            UIImage(named: "PaintedShale")?.draw(in: rect)
            let cg = context.cgContext
            cg.setBlendMode(.color)
            cg.setFillColor(pigment(tone, alpha: 0.74).cgColor)
            cg.fill(rect)
            cg.setBlendMode(.softLight)
            cg.setFillColor(pigment(tone, alpha: 0.45).cgColor)
            cg.fill(rect)
        }
    }

    func tendril(_ root: SCNNode, _ tone: UInt32, points: [SIMD3<Float>], radii: [Float]) {
        let sides = 7
        var mesh = ScenicMesh()
        for (i, at) in points.enumerated() {
            let direction = simd_normalize(points[min(i+1,points.count-1)] - points[max(i-1,0)])
            let axis = abs(direction.z) < 0.89 ? SIMD3<Float>(0,0,1) : [1,0,0]
            let cross = simd_normalize(simd_cross(direction,axis))
            let other = simd_cross(direction,cross)
            for j in 0...sides {
                let u = Float(j)/Float(sides), a = u * .pi * 2
                let normal = cross*cos(a)+other*sin(a)
                mesh.vertex(at+normal*radii[i],normal:normal,u:u,v:Float(i)/Float(points.count-1))
                if i < points.count-1 && j < sides {
                    let k = UInt32(i*(sides+1)+j), step = UInt32(sides+1)
                    mesh.quad(k,k+1,k+step,k+step+1)
                }
            }
        }
        let bark = node(mesh.geometry(),tone,on:root)
        let surface = material(tone).copy() as? SCNMaterial
        surface?.isDoubleSided = true
        bark.geometry?.firstMaterial = surface
    }

    func foliate(_ root: SCNNode, _ tint: UInt32, center: SIMD3<Float>, size: SIMD3<Float>, variant: Int) {
        let mesh = Self.rockTemplates[variant % Self.rockTemplates.count].copy() as! SCNGeometry
        let body = node(mesh,tint,at:.init(center.x,center.y,center.z),on:root)
        body.simdScale = size
        body.eulerAngles.y = Float(variant)*0.47
    }

    func tuftMeshMaterial() -> SCNMaterial {
        let surface = SCNMaterial()
        surface.diffuse.contents = UIColor.white
        surface.ambient.contents = pigment(0xB6C3E2)
        surface.specular.contents = UIColor.black
        surface.lightingModel = .lambert
        surface.isDoubleSided = true
        if !UIAccessibility.isReduceMotionEnabled {
            surface.shaderModifiers = [.geometry: """
                #pragma body
                float tip = _geometry.texcoords[0].y;
                float gust = sin(scn_frame.time * 1.45 + _geometry.position.x * 0.72 + _geometry.position.z * 0.57);
                float ripple = cos(scn_frame.time * 2.01 - _geometry.position.z * 0.93);
                _geometry.position.x += (gust * 0.13 + ripple * 0.043) * tip;
                _geometry.position.z += (gust * 0.063) * tip;
                """]
        }
        return surface
    }
}

extension ScenicMesh {
    mutating func blade(at base: TrailPoint, height: Float, breadth: Float, bearing: Float,
                        bend: Float, root: UInt32, tip: UInt32) {
        let tangent = SIMD3<Float>(cos(bearing),0,sin(bearing))
        let wind = SIMD3<Float>(-tangent.z,0,tangent.x)
        let origin = SIMD3<Float>(base.x,-0.038,base.y)
        let middle = origin + [0,height*0.53,0] + wind*bend*0.24
        let shoulder = origin + [0,height*0.81,0] + wind*bend*0.62
        let top = origin + [0,height,0] + wind*bend
        let normal = simd_normalize(wind*0.29 + [0,0.94,0])
        let upperNormal = simd_normalize(wind*0.19 + [0,0.98,0])
        let index = UInt32(vertices.count)
        vertex(origin-tangent*breadth*0.43,normal:normal,u:0,v:0,color:root)
        vertex(origin+tangent*breadth*0.43,normal:normal,u:1,v:0,color:root)
        let mid = blendPigments(root,tip,0.70)
        vertex(middle-tangent*breadth*0.48,normal:normal,u:0,v:0.51,color:mid)
        vertex(middle+tangent*breadth*0.48,normal:normal,u:1,v:0.51,color:mid)
        vertex(shoulder-tangent*breadth*0.31,normal:upperNormal,u:0.15,v:0.82,color:tip)
        vertex(shoulder+tangent*breadth*0.31,normal:upperNormal,u:0.85,v:0.82,color:tip)
        vertex(top,normal:upperNormal,u:0.5,v:1,color:tip)
        quad(index,index+1,index+2,index+3)
        quad(index+2,index+3,index+4,index+5)
        indices += [index+4,index+5,index+6]
    }

    mutating func canopyLeaf(at point: SIMD3<Float>, angle: Float, length: Float, width: Float, tint: UInt32) {
        let axis = SIMD3<Float>(cos(angle),0.28*sin(angle*2.1),sin(angle))
        let cross = SIMD3<Float>(-axis.z,0,axis.x)
        let top = SIMD3<Float>(0,1,0)
        let k = UInt32(vertices.count)
        vertex(point-axis*length*0.52,normal:top,u:0.5,v:0,color:blendPigments(tint,0x536093,0.17))
        vertex(point+cross*width,normal:top,u:1,v:0.47,color:tint)
        vertex(point-cross*width,normal:top,u:0,v:0.47,color:tint)
        vertex(point+[0,0.042,0],normal:top,u:0.5,v:0.53,color:blendPigments(tint,0xFFF0DA,0.27))
        vertex(point+axis*length*0.52,normal:top,u:0.5,v:1,color:tint)
        indices += [k,k+3,k+1,k,k+2,k+3,k+3,k+4,k+1,k+2,k+4,k+3]
    }

    mutating func blossom(at point: TrailPoint, height: Float, spread: Float, tone: UInt32, stem: UInt32, rotation: Float) {
        blade(at:point,height:height,breadth:0.034,bearing:rotation,bend:0.013,
              root:blendPigments(stem,0x30445C,0.47),tip:stem)
        let center = SIMD3<Float>(point.x,height,point.y)
        let normal = SIMD3<Float>(0,1,0)
        for i in 0..<5 {
            let theta = rotation + Float(i) * 1.2566
            let axis = SIMD3<Float>(cos(theta),0,sin(theta))
            let side = SIMD3<Float>(-axis.z,0,axis.x)
            let k = UInt32(vertices.count)
            vertex(center,normal:normal,u:0.5,v:0.72,color:blendPigments(tone,0xCE819C,0.33))
            vertex(center+axis*spread*0.67+side*spread*0.36+[0,0.024,0],normal:normal,u:0,v:0.81,color:tone)
            vertex(center+axis*spread*0.67-side*spread*0.36+[0,0.024,0],normal:normal,u:1,v:0.81,color:tone)
            vertex(center+axis*spread+[0,0.050,0],normal:normal,u:0.5,v:0.88,color:blendPigments(tone,0xFFF7DE,0.32))
            quad(k,k+1,k+2,k+3)
        }
        let k = UInt32(vertices.count)
        let size = spread*0.28
        for offset: SIMD3<Float> in [[-size,0,0],[0,0,-size],[0,0,size],[size,0,0]] {
            vertex(center+offset+[0,0.052,0],normal:normal,u:0.5,v:0.74,color:0xFFD878)
        }
        quad(k,k+1,k+2,k+3)
    }
}

extension RanchArt {
    func gelPigment(_ tone: UInt32) -> SCNMaterial {
        if let stored = gelMaterials[tone] { return stored }
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = pigment(tone)
        material.specular.contents = pigment(0xFFF0DC)
        material.shininess = 0.52
        material.emission.contents = pigment(tone)
        material.emission.intensity = 0.11
        material.shaderModifiers = [.surface: """
            #pragma body
            float rim = pow(1.0 - max(0.0f, dot(normalize(_surface.view), normalize(_surface.normal))), 2.8);
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.99, 0.76, 0.58), rim * 0.31);
            float foot = pow(1.0 - _surface.diffuseTexcoord.y, 3.0);
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(1.0,0.66,0.39), foot * 0.22);
            _surface.emission.rgb += _surface.diffuse.rgb * (0.04 + rim * 0.20 + foot * 0.13);
            """]
        gelMaterials[tone] = material
        return material
    }
}
