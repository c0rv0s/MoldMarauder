import SceneKit

extension Habitat {
    var hasTidalShore: Bool {
        self == .cave || self == .yurt || self == .space || self == .dream
    }

    var shoreColors: (rock: UInt32, shallows: UInt32) {
        switch self {
        case .saltern: (0xC6CBD2,0xB8C9D4)
        case .tuft: (0xBD99B4,0xAAC7C3)
        case .cave: (0x858C80, 0x69C8B4)
        case .yurt: (0x767E80, 0x71ADA5)
        case .space: (0x827E66, 0x87A485)
        case .dream: (0x998A9E, 0xAABBD8)
        default: (blendPigments(planetColors.grass, 0x71656D, 0.60), planetColors.ocean)
        }
    }
}

extension RanchArt {
    /// A single curved mesh carries the shallow shelf and wash around the islands.
    func tidalShallows(_ areas: [TrailArea], habitat: Habitat) -> SCNNode {
        var mesh = ScenicMesh()
        let segments = 168
        let lanes: [Float] = [-0.28, 0.0, 0.35, 0.75, 1.0]
        for area in areas {
            let first = UInt32(mesh.vertices.count)
            let stride = UInt32(lanes.count)
            let frequency = max(4, (simd_length(area.radius) * PlanetSurface.scale(at:area.center) * 0.47).rounded())
            for i in 0...segments {
                let u = Float(i)/Float(segments)
                let angle = Float(i % segments) * 2 * .pi / Float(segments)
                let radial = TrailPoint(cos(angle),sin(angle))
                let shore = area.center + area.radius * radial * area.shoreline(angle) * 1.079
                let meters = max(0.18, simd_length(radial * PlanetSurface.metric(at:shore,height:0)))
                let width = 1.7 + 0.38*sin(3*angle+Float(area.id)) + 0.30*cos(5*angle)
                for (j,lane) in lanes.enumerated() {
                    let p = shore + radial*(lane*width/meters)
                    let up = PlanetSurface.normal(p)
                    mesh.vertex(up*(PlanetSurface.radius-0.148),normal:up,u:u*frequency,v:lane)
                    if i < segments && j+1 < lanes.count {
                        let k = first+UInt32(i)*stride+UInt32(j)
                        mesh.quad(k,k+stride,k+1,k+stride+1)
                    }
                }
            }
        }
        let node = SCNNode(geometry:mesh.geometry())
        let ink = SCNMaterial()
        ink.lightingModel = .lambert
        ink.diffuse.contents = pigment(habitat.shoreColors.shallows)
        ink.isDoubleSided = true
        ink.writesToDepthBuffer = false
        ink.blendMode = .alpha
        ink.transparencyMode = .aOne
        ink.shaderModifiers = [.surface:"""
            #pragma arguments
            float flow;
            #pragma transparent
            #pragma body
            float2 uv = _surface.diffuseTexcoord;
            float a = uv.x * 6.2831853;
            float t = scn_frame.time * flow;
            float y = uv.y + 0.028*sin(a+t) + 0.017*cos(2.0*a-0.7*t);
            float edge = 1.0-smoothstep(0.018,0.077,abs(y-0.030));
            float swell = 0.27+0.065*cos(a+t*0.56)+0.038*sin(2.0*a-t);
            float crest = (1.0-smoothstep(0.010,0.038,abs(y-swell))) * smoothstep(-0.38,0.73,sin(a-t*0.48));
            float light = cos(a*2.0+1.8*sin(uv.y*7.2+t*0.4))+cos(uv.y*21.0+1.3*sin(a-t*0.32));
            float caustic = (1.0-smoothstep(0.03,0.23,abs(light-0.24))) * (1.0-smoothstep(0.22,0.91,y));
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb,float3(0.85,0.98,0.90),0.82*edge+0.56*crest+0.14*caustic);
            """, .fragment:"""
            #pragma transparent
            #pragma body
            float bank = 1.0-smoothstep(0.05,1.0,_surface.diffuseTexcoord.y);
            _output.color *= bank * 0.88;
            """]
        ink.setValue(NSNumber(value:UIAccessibility.isReduceMotionEnabled ? 0 : 0.66),forKey:"flow")
        node.geometry?.firstMaterial = ink
        node.castsShadow = false
        node.renderingOrder = 1
        return node
    }
    func shoals(around area: TrailArea) -> SCNNode {
        let root = SCNNode()
        let ink = SCNMaterial()
        ink.diffuse.contents = pigment(blendPigments(area.habitat.planetColors.ocean,0x254B58,0.82))
        ink.lightingModel = .lambert
        ink.transparency = 0.38
        ink.writesToDepthBuffer = false
        var mesh = ScenicMesh()
        let outline: [TrailPoint] = [[0,-0.44],[-0.09,-0.35],[-0.12,-0.16],[-0.21,0.03],[-0.10,-0.015],
            [-0.035,0.18],[-0.13,0.34],[0,0.29],[0.13,0.34],[0.035,0.18],[0.10,-0.015],[0.20,0.04],[0.12,-0.16],[0.09,-0.35]]
        let shapes: [(x:Float,z:Float,size:Float)] = [(0.92,0.22,0.91),(1.47,-0.33,0.73),
            (1.87,0.42,0.85),(1.22,0.94,0.67)]
        for fish in shapes {
            let start = UInt32(mesh.vertices.count)
            let yaw = atan2(fish.z,fish.x)
            for p in outline {
                let x = (p.x*cos(yaw)-p.y*sin(yaw))*fish.size+fish.x
                let z = (p.y*cos(yaw)+p.x*sin(yaw))*fish.size+fish.z
                mesh.vertex([x,0,z],normal:[0,1,0],u:0,v:0)
            }
            let faces: [UInt32] = [0,1,13,1,2,12,1,12,13,2,3,4,2,4,10,2,10,12,
                                   10,11,12,4,5,9,4,9,10,5,6,7,5,7,9,7,8,9]
            mesh.indices.append(contentsOf:faces.map { start+$0 })
        }
        let geometry = mesh.geometry()
        ink.isDoubleSided = true
        geometry.firstMaterial = ink
        for (i,angle): (Int,Float) in [0.08,2.91,4.49].enumerated() {
            let radial = TrailPoint(cos(angle),sin(angle))
            let coast = area.center+radial*area.radius*area.shoreline(angle)*1.08
            let p = coast+radial*3.10/PlanetSurface.metric(at:coast,height:0)
            let school = SCNNode(geometry:geometry)
            school.castsShadow = false
            PlanetSurface.place(school,at:p,height:-0.167,yaw:angle)
            root.addChildNode(school)
            if !UIAccessibility.isReduceMotionEnabled {
                school.runAction(.repeatForever(.rotateBy(x:0,y:2 * .pi,z:0,duration:Double(25+i*4))))
            }
        }
        return root
    }

}

extension PlanetGarden {
    /// Broad chipped shoulders and a tilted top give stones a different silhouette from foliage.
    mutating func ledgestone(_ size: SIMD3<Float>, tone: UInt32, planted: Bool = false) {
        let base = blendPigments(tone,0x45515D,0.48)
        let face = blendPigments(tone,0xBA9C8B,0.24)
        let top = blendPigments(tone,0xDCCBA8,0.30)
        let profile: [(Float,Float,UInt32)] = [(0.79,-0.20,base),(1,0.10,base),(0.98,0.53,face),
            (0.86,0.78,tone),(0.72,0.93,top),(0.01,0.98,top)]
        rings(.zero,size,profile,sides:8,rough:0.21,planted:planted)
    }

    mutating func tideRocks(_ area: TrailArea, crossings: [TrailCrossing]) {
        let colors = area.habitat.shoreColors
        let count = area.id == 0 ? 11 : max(1,Int((5*sqrt(area.sceneryFraction)).rounded()))
        for i in 0..<count {
            let angle = Float(i)*2.39996 + Float(area.id)*0.74
            let d = TrailPoint(cos(angle),sin(angle))
            let shore = area.center + area.radius*d*area.shoreline(angle)*1.08
            let metric = PlanetSurface.metric(at:shore,height:0)
            let tangent = simd_normalize(TrailPoint(-d.y,d.x)*metric)
            let outward = simd_normalize(d*metric)
            for j in 0..<(i%3 == 0 ? 3 : 2) {
                let along: Float = j == 0 ? 0 : j == 1 ? 1.34 : -1.03
                let p = shore+(tangent*along + outward*(j == 0 ? -0.18 : 0.59+0.23*Float(j)))/metric
                guard !crossings.contains(where:{ span in
                    let t = min(1,max(0,span.lineProgress(p)))
                    return simd_length((span.point(at:t)-p)*metric) < span.width*0.5+1.3
                }) else { continue }
                if area.hasCreek {
                    let creek = area.creek(at:p.x)
                    if abs(p.y-creek.center)<creek.width*1.7 { continue }
                }
                move(to:p,height:-0.20,turn:angle+Float(j)*0.67)
                let s: Float = (j == 0 ? 1.18 : 0.57)*(1+0.28*sin(angle*3))
                if j == 0 && i%3 != 1 {
                    let turf = area.habitat.planetColors.grass
                    let bank = area.elevation(at:shore)
                    let h = min(1.26,max(0.39,(bank+0.13)/scale))
                    rings(.zero,[s*1.32,h,s*0.88],[(0.90,-0.12,colors.rock),(1.0,0.26,colors.rock),
                          (0.93,0.53,blendPigments(colors.rock,0xD7AD8A,0.41)),(0.90,0.65,colors.rock),
                          (0.96,0.73,blendPigments(turf,colors.rock,0.46)),(0.91,0.89,turf),
                          (0.70,0.98,turf),(0.01,1.0,turf)],sides:10,rough:0.17)
                } else {
                    ledgestone([s*1.21,s*0.73,s*0.86],tone:colors.rock)
                }
            }
        }
    }

    mutating func lilyPad(_ center: SIMD3<Float>, radius: Float, tone: UInt32, bloom: Bool) {
        let first = UInt32(mesh.vertices.count)
        let segments = 14
        let up = frame.act([0,1,0])
        for j in 0...segments {
            let angle = 0.30 + Float(j)/Float(segments)*5.67
            let d = SIMD3<Float>(cos(angle),0,sin(angle))
            for (k,r): (Int,Float) in [0.015,0.88,1.0].enumerated() {
                let lift: Float = k == 1 ? 0.075 : (k == 2 ? 0.032 : 0)
                let p = center + (d*r + [0,lift,0])*radius
                let c = k == 2 ? blendPigments(tone,0xD4DE92,0.40) : tone
                mesh.vertex(anchor+frame.act(p*scale),normal:up,u:0,v:0,color:c)
            }
            if j < segments {
                let k = first+UInt32(j*3)
                mesh.quad(k,k+3,k+1,k+4)
                mesh.quad(k+1,k+4,k+2,k+5)
            }
        }
        guard bloom else { return }
        let bud = center+[0,radius*0.11,0]
        for k in 0..<7 {
            let a = Float(k)*0.898
            let tip = SIMD3<Float>(cos(a),0.70,sin(a))*radius*0.58
            leaf(from:bud,to:bud+tip,width:radius*0.16,tone:k%2 == 0 ? 0xF9C6C8 : 0xFFF1D5)
        }
        bulb(bud+[0,radius*0.21,0],[0.19,0.16,0.19]*radius,0xEFC268,sides:6,rings:3)
    }
}
