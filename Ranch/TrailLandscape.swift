import SceneKit
import UIKit
import simd

struct TrailLighting {
    let zenith: UInt32
    let horizon: UInt32
    let sunlight: UInt32
    let shade: UInt32
    let motes: UInt32
    let fogStart: CGFloat
    let fogEnd: CGFloat

    init(_ zenith: UInt32, _ horizon: UInt32, _ sunlight: UInt32, _ shade: UInt32,
         _ motes: UInt32, _ fogStart: CGFloat = 32, _ fogEnd: CGFloat = 93) {
        self.zenith = zenith
        self.horizon = horizon
        self.sunlight = sunlight
        self.shade = shade
        self.motes = motes
        self.fogStart = fogStart
        self.fogEnd = fogEnd
    }
}

extension TrailSite {
    var lighting: TrailLighting {
        switch self {
        case .ranch: .init(0x547ED6,0xB4D6DA,0xFFF0D2,0x98B7F1,0xFFF0B6)
        case .field(.cave): .init(0x454265,0xA49AAF,0xFFE2BE,0x9FB7DC,0xFFE3AB,27,83)
        case .field(.forest): .init(0xA88CAC,0xD6B4B2,0xFFE7BF,0xABC9D2,0xFFDE99)
        case .field(.yurt): .init(0x487AC9,0xBBD6F1,0xFFF0D3,0xA1B5E8,0xFFF0A7,35,108)
        case .field(.apartment): .init(0x483870,0xDC9DAA,0xFFCEAA,0xAD9BE7,0xFFDC93,32,84)
        case .field(.yacht): .init(0x3E83D9,0xAAE7EE,0xFFF1D2,0x98B6FA,0xFFF4C9)
        case .field(.space): .init(0x17183D,0x484376,0xF1CBEB,0x9CC5FF,0xB4F7F5,36,110)
        case .field(.dream): .init(0x776BC9,0xF0B9E9,0xFFE1D4,0xB2A9F6,0xFFF2AC,30,87)
        case .field(.saltern): .init(0x77BADB,0xCCDCE5,0xFFF3DF,0xB5C5D8,0xF9D9BA)
        case .field(.tuft): .init(0xACAFDD,0xEAC6D6,0xFFF0D5,0xC5B5DA,0xFFE9AE)
        case .field(.rift): .init(0x271C56,0x855998,0xFFCCE9,0xA792FC,0xFFA4D9,29,86)
        }
    }
}

extension RanchArt {
    func skyBackdrop(_ style: TrailLighting, clouds: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let colors = [style.zenith,blendPigments(style.zenith,style.horizon,0.36),style.horizon].map { pigment($0).cgColor } as CFArray
        return UIGraphicsImageRenderer(size:.init(width:512,height:768),format:format).image { context in
            let cg = context.cgContext
            if let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:[0,0.54,1]) {
                cg.drawLinearGradient(gradient,start:.zero,end:.init(x:0,y:768),options:[.drawsAfterEndLocation])
            }
            if clouds {
                for (x,y,scale): (CGFloat,CGFloat,CGFloat) in [(10,145,1.0),(356,269,1.18),(223,407,0.68),(-133,454,1.29)] {
                    cg.setFillColor(pigment(0xFFF1F2,alpha:0.25).cgColor)
                    let shape = CGMutablePath()
                    shape.move(to:.init(x:x,y:y))
                    shape.addCurve(to:.init(x:x+178*scale,y:y-13*scale),control1:.init(x:x+71*scale,y:y-24*scale),
                                   control2:.init(x:x+121*scale,y:y+1*scale))
                    shape.addCurve(to:.init(x:x+27*scale,y:y+17*scale),control1:.init(x:x+165*scale,y:y+15*scale),
                                   control2:.init(x:x+78*scale,y:y+29*scale))
                    shape.closeSubpath()
                    cg.addPath(shape)
                    cg.fillPath()
                }
            }
        }
    }

    func windSeeds(_ tint: UInt32) -> SCNNode {
        let emitter = SCNNode()
        guard !UIAccessibility.isReduceMotionEnabled else { return emitter }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size:.init(width:32,height:32),format:format).image { ctx in
            let colors = [UIColor.white.cgColor,pigment(0xFFFFFF,alpha:0.0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:[0,1]) else { return }
            let center = CGPoint(x:16,y:16)
            ctx.cgContext.drawRadialGradient(gradient,startCenter:center,startRadius:2.5,endCenter:center,endRadius:14,options:[])
        }
        let pollen = SCNParticleSystem()
        pollen.particleImage = image
        pollen.particleColor = pigment(tint,alpha:0.55)
        pollen.blendMode = .additive
        pollen.birthRate = 16
        pollen.particleLifeSpan = 6.0
        pollen.particleLifeSpanVariation = 1.7
        pollen.particleSize = 0.085
        pollen.particleSizeVariation = 0.047
        pollen.particleVelocity = 0.34
        pollen.particleVelocityVariation = 0.15
        pollen.spreadingAngle = 111
        pollen.emittingDirection = .init(0.64,0.87,-0.25)
        pollen.emitterShape = SCNBox(width:23,height:4.6,length:22,chamferRadius:0)
        pollen.birthLocation = .volume
        pollen.isAffectedByGravity = false
        pollen.isLightingEnabled = false
        emitter.addParticleSystem(pollen)
        return emitter
    }

    func streamMaterial(_ tint: UInt32, flowing: Bool, fade: Bool = false) -> SCNMaterial {
        let material = SCNMaterial()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let tile = UIGraphicsImageRenderer(size:.init(width:8,height:8),format:format).image { context in
            context.cgContext.setFillColor(pigment(tint).cgColor)
            context.cgContext.fill(.init(x:0,y:0,width:8,height:8))
        }
        material.diffuse.contents = tile
        material.emission.contents = pigment(tint)
        material.emission.intensity = flowing ? 0.19 : 0.10
        material.specular.contents = pigment(0xBCE8F8)
        material.shininess = 0.54
        material.lightingModel = .blinn
        material.isDoubleSided = true
        let speed = UIAccessibility.isReduceMotionEnabled ? "0.0" : (flowing ? "2.8" : "0.44")
        material.shaderModifiers = [.surface: """
            #pragma body
            float2 uv = _surface.diffuseTexcoord;
            float2 p = uv * \(flowing ? "8.0" : "17.0");
            float t = scn_frame.time * \(speed);
            p.y += t;
            float ripple = sin(p.x * 2.14 + sin(p.y * \(flowing ? "0.49" : "1.61")) * 0.71);
            float crossWave = sin(p.x * 0.82 - p.y * 2.18 + t * 0.46);
            float web = pow(max(0.0f, ripple * 0.70 + crossWave * 0.30), 7.0);
            float shimmer = 0.5 + 0.5 * sin(p.x * 0.71 + p.y * 0.81);
            _surface.diffuse.rgb *= (0.84 + shimmer * 0.16);
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.68, 0.92, 1.0), web * \(flowing ? "0.43" : "0.26"));
            _surface.emission.rgb += float3(0.19, 0.35, 0.35) * web * 0.12;
            """]
        if fade {
            material.transparency = 0.89
            material.writesToDepthBuffer = false
        }
        return material
    }

    func fallsSheet(_ root: SCNNode, tint: UInt32, at origin: SIMD3<Float>, width: Float, height: Float) {
        var sheet = ScenicMesh()
        let steps = 12
        for row in 0...steps {
            let t = Float(row)/Float(steps)
            let y = height*(1-t)
            let bulge = 0.25 + pow(t,3.3)*0.67
            let spread = (0.61+pow(t,2.4)*0.39)*width
            for i in 0...steps {
                let u = Float(i)/Float(steps)
                let x = (u-0.5)*spread
                let curl = 0.10*sin(u * .pi*4 + t*1.9) + pow(abs(u-0.50)*2,2.2)*0.17
                sheet.vertex([x,y,bulge+curl],normal:[0,0.13,0.99],u:u,v:1-t)
                if row < steps && i < steps {
                    let k = UInt32(row*(steps+1)+i)
                    sheet.quad(k,k+UInt32(steps+1),k+1,k+UInt32(steps+2))
                }
            }
        }
        let node = SCNNode(geometry:sheet.geometry())
        node.geometry?.firstMaterial = streamMaterial(tint,flowing:true,fade:true)
        node.simdPosition = origin
        node.castsShadow = false
        root.addChildNode(node)
    }

    func bankside(_ root: SCNNode, area: TrailArea, tint: UInt32, depth: Float) {
        var skirt = ScenicMesh()
        let sides = 104
        let rings: [(Float,Float)] = [(-depth,0.83),(-depth*0.83,0.90),(-depth*0.62,0.93),(-depth*0.51,0.992),
                                     (-depth*0.36,0.987),(-depth*0.19,1.027),(-0.13,1.026),(-0.054,1.027)]
        for (row, ring) in rings.enumerated() {
            let (height, width) = ring
            for segment in 0...sides {
                let u = Float(segment)/Float(sides), a = u * .pi*2
                let ripple = shoreWave(a,area:area)
                let rocks = 1 + 0.030*sin(a*19) + 0.021*cos(a*25+Float(row%3))
                let scale = width*ripple*(row < 6 ? rocks : 1)
                let x = cos(a)*area.radius.x*scale, z = sin(a)*area.radius.y*scale
                let y = height + (row < 6 ? sin(a*11+Float(row)*0.69)*0.17 : 0)
                let surface = simd_normalize(SIMD3<Float>(cos(a),0.16,sin(a)))
                skirt.vertex([x,y,z],normal:surface,u:u*3.6,v:(1+y/depth))
                if row < rings.count-1 && segment < sides {
                    let k = UInt32(row*(sides+1)+segment), stride = UInt32(sides+1)
                    skirt.quad(k,k+stride,k+1,k+stride+1)
                }
            }
        }
        let cliff = SCNNode(geometry:skirt.geometry())
        cliff.geometry?.firstMaterial = stratifiedStone(tint)
        root.addChildNode(cliff)
    }

    func shoreWave(_ a: Float, area: TrailArea) -> Float {
        1.035 + sin(a*3+Float(area.id))*0.032 + cos(a*7)*0.021 + sin(a*13+Float(area.id))*0.008
    }

    func shoreRipples(_ container: SCNNode, map: TrailMap, level: Float, tint: UInt32, foam: UInt32) {
        let undertone = SCNMaterial()
        undertone.lightingModel = .constant
        undertone.diffuse.contents = pigment(tint,alpha:0.39)
        undertone.isDoubleSided = true
        undertone.writesToDepthBuffer = false
        let lace = SCNMaterial()
        lace.lightingModel = .constant
        lace.diffuse.contents = pigment(foam,alpha:0.54)
        lace.isDoubleSided = true
        lace.writesToDepthBuffer = false
        for area in map.areas where area.height < level + 4.4 {
            for index in 0..<2 {
                var mesh = ScenicMesh()
                for step in 0...96 {
                    let t = Float(step)/96, a = 2 * Float.pi*t
                    let swell = shoreWave(a,area:area) * (1.045 + Float(index)*0.066)
                    let width = index == 0 ? 0.35 : 0.056+pow(max(0,sin(a*4+0.7)),1.7)*0.20
                    let x = cos(a)*area.radius.x*swell+area.center.x, z = sin(a)*area.radius.y*swell+area.center.y
                    let y = level + 0.017 + Float(index)*0.006
                    mesh.vertex([x-cos(a)*width,y,z-sin(a)*width],normal:[0,1,0],u:t,v:0)
                    mesh.vertex([x+cos(a)*width,y,z+sin(a)*width],normal:[0,1,0],u:t,v:1)
                    if step < 96 {
                        let k = UInt32(step*2)
                        mesh.quad(k,k+1,k+2,k+3)
                    }
                }
                let line = SCNNode(geometry:mesh.geometry())
                line.geometry?.firstMaterial = index == 0 ? undertone : lace
                line.castsShadow = false
                line.renderingOrder = 3
                container.addChildNode(line)
            }
        }
    }

    func meadow(_ root: SCNNode, area: TrailArea, palette: HabitatPalette, site: TrailSite,
                tracks: [TrailTrack], blockers: [TrailObstacle], nests: [WildNest], crossings: [TrailCrossing],
                rng: inout TrailRandom) {
        let colors: [UInt32]
        let grass: Bool
        switch site {
        case .ranch: colors = [0x74AF77,0xA9C96D,0xD7CD74,0x6DC1A2]; grass = true
        case .field(.cave): colors = [0x497B78,0x669992,0x967D99,0x748297]; grass = true
        case .field(.forest): colors = [0x497968,0x7F9869,0x9E8267,0x62918A]; grass = true
        case .field(.yurt): colors = [0x8ABE89,0xD0C875,0x75B9AE,0xEDA388]; grass = true
        case .field(.apartment): colors = [0x89B99C,0xBCA5D9,0xE5A3BF,0xC0C686]; grass = false
        case .field(.yacht): colors = [0x7EC9A5,0xA6C77B,0xE5B571,0xF9D38A]; grass = area.id != 1
        case .field(.space): colors = [0x8294CF,0xAD88D4,0x87CEE1,0xDAABD9]; grass = false
        case .field(.dream): colors = [0xB29DDA,0xE0A8D2,0xF6CE9F,0x9AD5DC]; grass = true
        case .field(.saltern): colors = [0xCA465B,0xDF6E78,0xF2ECE4,0xADBEC9]; grass = false
        case .field(.tuft): colors = [0xE7A1BE,0xBAB5D5,0xE9BE84,0xAECBC0]; grass = true
        case .field(.rift): colors = [0xA080C8,0xC975B2,0x7B88DA,0xB4A4DA]; grass = true
        }
        let painted = [.ranch, .field(.cave), .field(.forest), .field(.yurt)].contains(site)
        let plants = SCNNode()
        var mesh = ScenicMesh()
        let patchCount = grass ? (area.id == 0 ? 565 : 395) : 116
        for i in 0..<patchCount {
            let angle = Float.random(in:0...(Float.pi*2),using:&rng)
            let radius = sqrt(Float.random(in:0.015...1,using:&rng))
            let p = TrailPoint(cos(angle)*area.radius.x*radius,sin(angle)*area.radius.y*radius)
            let absolute = area.center+p
            let pattern = sin(p.x*0.48+p.y*0.27) + sin(p.x*0.17-p.y*0.62)
            let width = tracks.map { $0.distance(to:p) - $0.width*0.49 }.min() ?? 10
            guard width > -0.15, !blockers.contains(where:{ simd_distance($0.at,p)<$0.radius*0.80 }),
                  !nests.contains(where:{ simd_distance($0.position,absolute) < 0.77 }),
                  !crossings.contains(where:{
                      let t = $0.lineProgress(absolute)
                      return (0...1).contains(t) && simd_distance($0.point(at:t),absolute) < $0.width*0.47
                  }) else { continue }
            if !grass && (pattern < 0.60 || width < 2.1) { continue }
            if painted {
                if i.isMultiple(of: 5) && width > 0.45 && pattern > -0.80 {
                    let size = Float.random(in:0.40...0.94,using:&rng)
                    paintedPlant("WoodlandFern",on:plants,x:p.x,z:p.y,height:size,width:size*2.00,
                                 mirror:angle > .pi)
                }
                continue
            }
            let patchColor: UInt32
            switch pattern {
            case ..<(-1.09): patchColor = colors[2]
            case ..<(-0.37): patchColor = colors[3]
            case ..<0.65: patchColor = colors[0]
            default: patchColor = colors[1]
            }
            let density = grass ? (pattern > -0.71 ? 10 : 7) : 5
            let comfort: Float = max(0.54,min(1,width*0.42+0.58))
            for j in 0..<density {
                let a = Float.random(in:0...6.28,using:&rng)
                let spread = Float.random(in:0.06...1.13,using:&rng)
                let point = p + [cos(a)*spread,sin(a)*spread]
                let edge = point/area.radius
                guard simd_length_squared(edge) < 1.043 else { continue }
                let height = Float.random(in:0.21...0.91,using:&rng)*comfort * (grass ? 1 : 0.65)
                let shade = blendPigments(patchColor,0x3A507F,0.40+Float(j%3)*0.05)
                let tip = blendPigments(patchColor, j.isMultiple(of:3) ? 0xFCE7B2 : 0xFFE7EC, Float.random(in:0.06...0.31,using:&rng))
                let bend = Float.random(in:0.08...0.31,using:&rng)
                mesh.blade(at:point,height:height,breadth:Float.random(in:0.084...0.22,using:&rng),bearing:a,bend:bend,root:shade,tip:tip)
            }
            if grass && i.isMultiple(of:4) && pattern < 0.97 {
                let glow: [UInt32] = [0xFFF0A8,0xFFD3E9,0xF0E4FF,palette.flora[0],0xFFAD99]
                let count = i.isMultiple(of:3) ? 4 : 2
                for j in 0..<count {
                    let a = Float(j)*2.17 + angle
                    let point = p + [cos(a)*0.53,sin(a)*0.53]
                    mesh.blossom(at:point,height:Float.random(in:0.38...0.91,using:&rng)*comfort,
                                 spread:Float.random(in:0.105...0.19,using:&rng),tone:glow[(i/4)%glow.count],
                                 stem:patchColor,rotation:a)
                }
            }
        }
        if painted {
            root.addChildNode(plants.flattenedClone())
            return
        }
        if grass {
            for track in tracks {
                for side: Float in [-1,1] {
                    for i in 1..<track.points.count {
                        let start = track.points[i-1], end = track.points[i]
                        let direction = simd_normalize(end-start)
                        let across = TrailPoint(direction.y,-direction.x) * side
                        let clump = (start+end)*0.50 + across*(track.width*0.56+0.54)
                        let tint = colors[(i+(side>0 ? 1 : 0))%colors.count]
                        for blade in 0..<24 {
                            let angle = Float(blade)*2.39996
                            let reach = sqrt(Float(blade)/24)
                            let point = clump + [cos(angle)*reach*0.69,sin(angle)*reach*0.61]
                            let world = area.center+point
                            guard area.contains(world,inset:0.5),
                                  tracks.allSatisfy({ $0.distance(to:point) > $0.width*0.42 }),
                                  !blockers.contains(where:{ simd_distance($0.at,point)<$0.radius }),
                                  !nests.contains(where:{ simd_distance($0.position,world)<0.98 })
                            else { continue }
                            let height = Float.random(in:0.24...0.72,using:&rng)
                            let warm = blendPigments(tint,0xFFE1C6,0.13+Float(blade%4)*0.073)
                            mesh.blade(at:point,height:height,breadth:Float.random(in:0.11...0.23,using:&rng),
                                       bearing:angle,bend:0.23,root:blendPigments(tint,0x3F4F7D,0.36),tip:warm)
                            if blade.isMultiple(of:5) {
                                let blush: UInt32 = side > 0 ? 0xFFD9AD : 0xFFD1EB
                                mesh.blossom(at:point,height:height+0.30,spread:0.16,tone:blush,stem:tint,rotation:angle)
                            }
                        }
                    }
                }
            }
        }
        guard !mesh.vertices.isEmpty else { return }
        let weeds = SCNNode(geometry:mesh.geometry())
        weeds.geometry?.firstMaterial = tuftMeshMaterial()
        weeds.castsShadow = false
        root.addChildNode(weeds)
    }
}
