import SceneKit
import UIKit
import simd

extension RanchArt {
    func dustDevilMold(_ root: SCNNode) {
        let vortex = SCNNode()
        vortex.name = MoldJoint.dustVortex.rawValue
        root.addChildNode(vortex)

        let profile: [(Float, Float)] = [
            (0.04,0.018),(0.12,0.18),(0.36,0.24),(0.63,0.37),(0.85,0.53),
            (1.08,0.64),(1.35,0.77),(1.53,0.86),(1.63,0.78),(1.63,0.59),
            (1.51,0.48),(1.31,0.34),(1.12,0.028)
        ]
        moldLathe(vortex,profile:profile,color:0xFFFFFF) { y, angle in
            let band = 0.5+0.5*cos(angle*2.0-y*12.0)
            return blendPigments(0xA96B45,0xE8B485,band*0.58+min(y/1.65,1)*0.36)
        }
        for lane in 0..<2 {
            let ribbon = (0...120).map { i -> SIMD3<Float> in
                let t = Float(i)/120
                let radius = 0.23+pow(t,0.93)*0.64
                let a = t*5.12*Float.pi+Float(lane)*Float.pi
                return [radius*cos(a),0.12+1.43*t,radius*sin(a)]
            }
            moldTube(vortex,points:ribbon,radius:{ t in
                max(0.014,(0.041+0.070*t)*sin(.pi*t))
            },tint:{ t in
                blendPigments(lane == 0 ? 0xDC9C65 : 0xCB8452,0xF9DAB1,t)
            })
        }
        for i in 0..<12 {
            let a = Float(i)*2.39996, high = Float(i%5)*0.11
            let radius = 0.81+0.057*Float(i%4)
            let grain = oval(vortex,i.isMultiple(of:2) ? 0xE9C296 : 0xB8774F,
                             radius*cos(a),1.04+high,radius*sin(a),0.028+high*0.11,0.024,0.029)
            grain.castsShadow = false
            grain.categoryBitMask = 2
        }
        placeMoldFace(.dustDevil,on:root,eyes:[0,0.99,0.647],scale:0.86)
    }

    func kiteMold(_ root: SCNNode) {
        let top: SIMD3<Float> = [-0.03,1.80,0.01]
        let left: SIMD3<Float> = [-0.72,1.11,-0.035]
        let right: SIMD3<Float> = [0.70,1.12,-0.035]
        let tip: SIMD3<Float> = [0.11,0.40,0.015]
        let center: SIMD3<Float> = [0,1.075,0.235]
        let outline = [top,left,tip,right]
        let colors: [UInt32] = [0xE38C60,0x6ABBBD,0xF3CF89,0x438FA7]
        var cloth = ScenicMesh()
        for (i, edge) in outline.enumerated() {
            let next = outline[(i+1)%outline.count]
            let normal = simd_normalize(simd_cross(edge-center,next-center))
            let base = UInt32(cloth.vertices.count)
            cloth.vertex(center,normal:normal,u:0.5,v:0.5,color:colors[i])
            cloth.vertex(edge,normal:normal,u:0,v:0,color:blendPigments(colors[i],0x596785,0.15))
            cloth.vertex(next,normal:normal,u:1,v:1,color:colors[i])
            cloth.indices += [base,base+1,base+2]
        }
        let sail = node(cloth.geometry(),0xFFFFFF,on:root)
        let finish = material(0xFFFFFF).copy() as! SCNMaterial
        finish.isDoubleSided = true
        sail.geometry?.firstMaterial = finish
        moldTube(root,points:outline+[top],radius:{ _ in 0.022 },tint:{ _ in 0xEEDCC3 })
        beam(root,0xA78563,top+[0,0,-0.044],tip+[0,0,-0.044],0.027)
        beam(root,0xA78563,left+[0,0,-0.030],right+[0,0,-0.030],0.023)
        moldTube(root,points:[tip,[0.27,0.29,0.002],[0.45,0.18,0.09],[0.68,0.24,0.15],[0.84,0.15,0.20]],
                 radius:{ _ in 0.018 },tint:{ _ in 0x795572 })
        for (x,y,z,color): (Float,Float,Float,UInt32) in [(0.47,0.19,0.08,0xE58C76),(0.78,0.185,0.17,0xE8C878)] {
            for side: Float in [-1,1] {
                let knot = oval(root,color,x+side*0.058,y,z,0.080,0.047,0.034)
                knot.eulerAngles.z = side*0.63+0.64
            }
        }
        placeMoldFace(.kite,on:root,eyes:[0,1.115,0.195],scale:0.72)
    }

    func angelMold(_ root: SCNNode) {
        oval(root,0xF5C86E,0,0.58,0,0.75,0.58,0.67,gloss:true)
        oval(root,0xF5C86E,0,0.25,0.08,0.66,0.24,0.59,gloss:true)
        placeMoldFace(.angel,on:root,eyes:[0,0.73,0.653],scale:0.96)
        hoop(root,0xFFE9A4,0.36,0.039,0,1.44,0.012,glow:true).eulerAngles.z = 0.08
        for side: Float in [-1,1] {
            let joint = moldWingJoint(root,side:side,at:[side*0.49,0.82,-0.20])
            oval(joint,0xF4ECE7,side*0.22,0.088,0,0.245,0.172,0.092)
            for i in 0..<4 {
                let row = Float(i)
                let feather = oval(joint,i.isMultiple(of:2) ? 0xFFFAE6 : 0xE8DFEE,
                                   side*(0.46-row*0.057),0.14-row*0.087,0.003+row*0.023,
                                   0.240-row*0.027,0.060+row*0.009,0.064,gloss:true)
                feather.eulerAngles.z = side*(0.57+row*0.10)
            }
        }
    }

    func nuclearMold(_ root: SCNNode) {
        for (x,y,z,r,height,tint,lean): (Float,Float,Float,CGFloat,CGFloat,UInt32,Float) in [
            (-0.50,0.66,-0.035,0.32,1.24,0x78D92C,0.18),
            (0.52,0.70,-0.08,0.33,1.34,0x8CE32A,-0.20),
            (0.15,0.86,-0.34,0.30,1.57,0x8CE82F,-0.10),
            (0,0.73,0.18,0.52,1.40,0x97EC35,0)
        ] {
            let rod = SCNNode()
            rod.simdPosition = [x,y,z]
            rod.eulerAngles.z = lean
            root.addChildNode(rod)
            let fuel = SCNCapsule(capRadius:r,height:height)
            fuel.radialSegmentCount = 24
            let billet = node(fuel,tint,on:rod,gloss:true)
            billet.geometry?.firstMaterial = uraniumSurface(tint)
            for side: Float in [-1,1] {
                let line = hoop(rod,0xC6F972,r*0.91,0.030,0,side*Float(height*0.26),0,glow:true)
                line.geometry?.firstMaterial = uraniumSurface(0xC2F85E)
            }
        }
        placeMoldFace(.nuclear,on:root,eyes:[0,0.90,0.681],scale:0.91)
        let trefoil = UIBezierPath()
        for sector in 0..<3 {
            let angle = Double(sector) * 2 * .pi / 3 + .pi / 2
            let from = angle - 0.43, to = angle + 0.43
            trefoil.move(to:CGPoint(x:0.039*cos(from),y:0.039*sin(from)))
            trefoil.addArc(withCenter:.zero,radius:0.107,startAngle:from,endAngle:to,clockwise:true)
            trefoil.addLine(to:CGPoint(x:0.039*cos(to),y:0.039*sin(to)))
            trefoil.addArc(withCenter:.zero,radius:0.039,startAngle:to,endAngle:from,clockwise:false)
            trefoil.close()
        }
        node(SCNShape(path:trefoil,extrusionDepth:0.007),0x2E5A20,at:.init(0,0.417,0.694),on:root)
        oval(root,0x2E5A20,0,0.417,0.700,0.025,0.025,0.009)
        let glow = SCNPlane(width:2.40,height:2.22)
        glow.firstMaterial = Self.uraniumAura
        let light = SCNNode(geometry:glow)
        light.name = MoldJoint.uraniumGlow.rawValue
        light.simdPosition = [0,0.80,-0.66]
        light.constraints = [SCNBillboardConstraint()]
        light.categoryBitMask = 2
        light.castsShadow = false
        light.opacity = 0.48
        root.addChildNode(light)
    }

    private func uraniumSurface(_ tint: UInt32) -> SCNMaterial {
        let surface = material(tint,gloss:true,glow:true).copy() as! SCNMaterial
        surface.emission.contents = pigment(0x7CDF27)
        surface.emission.intensity = 0.36
        return surface
    }

    private static let uraniumAura: SCNMaterial = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size:.init(width:64,height:64),format:format).image { context in
            let colors = [pigment(0xB5FF47,alpha:0.72).cgColor,pigment(0x86EF32,alpha:0.37).cgColor,
                          pigment(0x66D92D,alpha:0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:[0,0.52,1]) {
                let center = CGPoint(x:32,y:32)
                context.cgContext.drawRadialGradient(gradient,startCenter:center,startRadius:0,endCenter:center,endRadius:32,options:[])
            }
        }
        let surface = SCNMaterial()
        surface.lightingModel = .constant
        surface.diffuse.contents = image
        surface.isDoubleSided = true
        surface.writesToDepthBuffer = false
        surface.blendMode = .add
        return surface
    }()

    func aluminumMold(_ root: SCNNode) {
        let alloy = Self.polishedAluminum
        let head = oval(root,0xBAC7D0,0,0.68,0.015,0.762,0.64,0.67,gloss:true)
        head.geometry?.firstMaterial = alloy
        let base = oval(root,0xBAC7D0,0,0.234,-0.055,0.80,0.22,0.64,gloss:true)
        base.geometry?.firstMaterial = alloy
        for side: Float in [-1,1] {
            let flap = oval(root,0xBAC7D0,side*0.65,0.42,0,0.28,0.29,0.49,gloss:true)
            flap.eulerAngles.z = side*0.51
            flap.geometry?.firstMaterial = alloy
        }
        placeMoldFace(.aluminum,on:root,eyes:[0,0.78,0.655],scale:0.99)
    }

    private static let polishedAluminum: SCNMaterial = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let width = 192, height = 96
        let key = simd_normalize(SIMD3<Float>(-0.84,0.78,0.52))
        let fill = simd_normalize(SIMD3<Float>(0.78,0.28,0.63))
        let edge = simd_normalize(SIMD3<Float>(0.06,0.68,-0.82))
        let image = UIGraphicsImageRenderer(size:.init(width:width,height:height),format:format).image { renderer in
            let context = renderer.cgContext
            for y in 0..<height {
                let latitude = (.pi/2)-Float(y)*Float.pi/Float(height-1)
                let elevation = sin(latitude), widthAtLatitude = cos(latitude)
                let horizon = exp(-pow((elevation-0.035)*8.1,2))
                for x in 0..<width {
                    let angle = Float(x)*2*Float.pi/Float(width)
                    let direction: SIMD3<Float> = [widthAtLatitude*cos(angle),elevation,widthAtLatitude*sin(angle)]
                    let sky = blendPigments(0x8295A6,0xEBF4FF,pow(max(0,elevation),0.7))
                    let earth = blendPigments(0x4F5965,0xA1A59D,abs(elevation)*0.86)
                    let base = blendPigments(elevation >= 0 ? sky : earth,0x344456,horizon*0.76)
                    let softbox = pow(max(0,simd_dot(direction,key)),26)
                    let rim = 0.68*pow(max(0,simd_dot(direction,fill)),13)
                    let strip = 0.92*pow(max(0,simd_dot(direction,edge)),36)
                    let reflected = blendPigments(base,0xFFFFFF,min(1,softbox+rim+strip))
                    context.setFillColor(pigment(reflected).cgColor)
                    context.fill(CGRect(x:x,y:y,width:1,height:1))
                }
            }
        }
        let surface = SCNMaterial()
        surface.lightingModel = .blinn
        surface.diffuse.contents = pigment(0x222732)
        surface.specular.contents = UIColor(white:0.92,alpha:1)
        surface.shininess = 0.67
        surface.reflective.contents = image
        surface.reflective.intensity = 1
        surface.reflective.mipFilter = .linear
        return surface
    }()
}
