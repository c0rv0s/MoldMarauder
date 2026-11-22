import SceneKit

/// Each bank follows the spherical surface through its own birth, shower and evaporation.
final class PlanetWeather {
    private struct Track {
        var origin = TrailPoint.zero, drift = TrailPoint.zero
        var width: Float = 4, depth: Float = 2, altitude: Float = 8, yaw: Float = 0
        var rainStart: Float = 1, rainEnd: Float = 1
    }
    private final class Bank {
        let cloud: SCNNode
        let rain: SCNNode?
        let period: Double
        let offset: Double
        var generation = -1
        var shade = -1
        var track = Track()
        init(cloud: SCNNode, rain: SCNNode?, period: Double, offset: Double) {
            self.cloud = cloud; self.rain = rain; self.period = period; self.offset = offset
        }
    }
    let root = SCNNode()
    private let map: TrailMap
    private let seed: Int
    private let habitat: Habitat
    private var banks: [Bank] = []

    init(map: TrailMap, habitat: Habitat) {
        self.map = map
        self.habitat = habitat
        seed = habitat.level*127 + (map.site == .ranch ? 41 : 0)
        var rng = TrailRandom(state:UInt64(seed))
        let rainMesh = Self.rainGeometry()
        for i in 0..<7 {
            let cloud = SCNNode(geometry:Self.cloudGeometry(habitat:habitat,rng:&rng))
            cloud.name = "cloud"
            cloud.categoryBitMask = 2
            root.addChildNode(cloud)
            let rain = i < 2 ? SCNNode(geometry:rainMesh) : nil
            if let rain {
                rain.name = "rain"
                rain.categoryBitMask = 2
                rain.castsShadow = false
                rain.renderingOrder = 8
                root.addChildNode(rain)
            }
            let period = Double.random(in:70...112,using:&rng)
            let offsets = [0.40,0.05,0.60,0.88,0.26,0.67,0.13]
            let offset = offsets[i]+Double.random(in:-0.04...0.04,using:&rng)
            banks.append(Bank(cloud:cloud,rain:rain,period:period,offset:offset))
        }
    }

    private func track(for slot: Int, generation: Int) -> Track {
        var rng = TrailRandom(state:UInt64(seed+slot*8131) &+ UInt64(generation) &* 104729)
        let areaIndex: Int
        if slot == 0 && generation.isMultiple(of:2) { areaIndex = 0 }
        else if slot == 1 && generation.isMultiple(of:3) { areaIndex = 3 % map.areas.count }
        else { areaIndex = (slot+generation+Int.random(in:0...3,using:&rng)) % map.areas.count }
        let area = map.areas[areaIndex]
        var t = Track()
        let jitter = TrailPoint(Float.random(in:-0.5...0.5,using:&rng),Float.random(in:-0.5...0.5,using:&rng))
        t.origin = area.center + area.radius*jitter
        if slot == 0 && generation == 0 { t.origin = TrailMap.ranchCenter + [-6,-6] }
        let direction = Float.random(in:-0.72...0.68,using:&rng)+Float(seed%5)*0.20
        t.drift = TrailPoint(cos(direction),sin(direction))*Float.random(in:15...29,using:&rng)
        t.width = .random(in:3.4...5.6,using:&rng)
        t.depth = t.width*Float.random(in:0.42...0.70,using:&rng)
        t.altitude = Float.random(in:7.2...10,using:&rng) + max(0,area.height)
        t.yaw = .random(in:-0.95...0.95,using:&rng)
        let wet: Float
        switch habitat {
        case .forest,.apartment: wet = 0.24
        case .yacht: wet = 0.34
        case .yurt,.space: wet = 0.93
        default: wet = 0.72
        }
        if slot < 2 && (slot == 0 && generation == 0 && habitat == .cave || Float.random(in:0..<1,using:&rng)<wet) {
            t.rainStart = .random(in:0.30...0.49,using:&rng)
            t.rainEnd = t.rainStart + Float.random(in:0.21...0.33,using:&rng)
        }
        return t
    }

    private func smooth(_ lo: Float,_ hi: Float,_ x: Float) -> Float {
        let t = min(1,max(0,(x-lo)/(hi-lo)))
        return t*t*(3-2*t)
    }

    func update(time: TimeInterval, camera: SIMD3<Float>, keeper: SIMD3<Float>, zoom: Float, reduced: Bool) {
        let ray = camera-keeper, length = max(simd_length_squared(ray),0.01)
        for (i,bank) in banks.enumerated() {
            let cycles = time/bank.period+bank.offset, generation = Int(floor(cycles))
            if generation != bank.generation {
                bank.generation = generation
                bank.track = track(for:i,generation:generation)
            }
            let age = Float(cycles-floor(cycles)), t = bank.track
            let growth = smooth(0.045,0.30,age)*(1-smooth(0.73,0.98,age))
            bank.cloud.isHidden = growth < 0.013
            if bank.cloud.isHidden { bank.rain?.isHidden = true; continue }
            let bend = sin(age*4.7+Float(i))*1.75
            let p = t.origin + t.drift*(age-0.48) + [-bend*0.22,bend]
            let frame = PlanetSurface.frame(p)
            let turn = frame*simd_quatf(angle:t.yaw+0.15*sin(age*3),axis:[0,1,0])
            let up = frame.act(SIMD3<Float>(0,1,0))
            let roof = t.altitude+0.36*sin(age*6+Float(i))
            let center = up*(PlanetSurface.radius+roof)
            let along = simd_dot(center-keeper,ray)/length
            let separation = simd_distance(center,keeper+ray*min(1,max(0,along)))
            let sight = smooth(t.width*0.55,t.width*1.55,separation)
            let cameraClear = smooth(t.width*1.10,t.width*2.12,simd_distance(center,camera))
            let clear = zoom < 3.5 ? min(cameraClear,along>0 ? sight : 1) : 1
            let rain = smooth(t.rainStart,t.rainStart+0.07,age)*(1-smooth(t.rainEnd-0.07,t.rainEnd,age))
            let shade = Int((rain*20).rounded())
            if bank.shade != shade {
                bank.shade = shade
                let color = blendPigments(0xFFFFFF,0x8EA2BA,Float(shade)/20)
                bank.cloud.geometry?.firstMaterial?.diffuse.contents = pigment(color)
            }
            bank.cloud.simdPosition = center
            bank.cloud.simdOrientation = turn
            bank.cloud.simdScale = [t.width*(0.30+growth*0.70),t.depth*(0.18+growth*0.55+0.25*rain),t.depth*(0.22+growth*0.78)]
            bank.cloud.opacity = CGFloat(smooth(0.01,0.39,growth)*(0.025+0.975*clear))
            bank.cloud.castsShadow = growth > 0.6 && clear > 0.7
            if let drops = bank.rain {
                drops.isHidden = rain < 0.012
                if drops.isHidden { continue }
                // Start below the lowest shoreline. The depth buffer clips streaks at land and water.
                drops.simdPosition = up*(PlanetSurface.radius-0.42)
                drops.simdOrientation = turn
                drops.simdScale = [t.width*0.82,roof+0.42,t.depth*0.85]
                drops.opacity = CGFloat(rain*(reduced ? 0.34 : 0.72))
            }
        }
    }

    private struct Puff {
        let x,y,z,rx,ry,rz: Float
    }

    private static func cloudGeometry(habitat: Habitat, rng: inout TrailRandom) -> SCNGeometry {
        // Sample the envelope of overlapping lobes for one continuous, scalloped cloud skin.
        var puffs = [Puff(x:0,y:0,z:0,rx:1,ry:0.37,rz:0.72)]
        for i in 0..<5 {
            let x = Float(i)*0.335-0.67
            let crown = 1-abs(x)*0.85
            puffs.append(Puff(x:x,y:0.11*crown,z:.random(in:-0.16...0.16,using:&rng),
                              rx:.random(in:0.28...0.39,using:&rng),ry:crown*Float.random(in:0.70...1.08,using:&rng),
                              rz:.random(in:0.55...0.90,using:&rng)))
        }
        func point(_ x: Float,_ a: Float) -> SIMD3<Float> {
            let y = sin(a), z = cos(a)
            var radius: Float = 0.001
            for p in puffs {
                let dy = y/p.ry, dz = z/p.rz, sy = p.y/p.ry, sz = p.z/p.rz
                let aa = dy*dy+dz*dz, b = dy*sy+dz*sz, dx = (x-p.x)/p.rx
                let disc = b*b-aa*(dx*dx+sy*sy+sz*sz-1)
                if disc > 0 { radius = max(radius,(b+sqrt(disc))/aa) }
            }
            let height = radius*y
            return [x,height < 0 ? height*0.46 : height,radius*z]
        }
        var m = ScenicMesh()
        let cols = 42, rows = 20
        for j in 0...cols {
            let x = Float(j)/Float(cols)*2.16-1.08
            for k in 0...rows {
                let a = Float(k%rows)*2 * .pi/Float(rows), p = point(x,a)
                let normal = simd_cross(point(x+0.012,a)-point(x-0.012,a),point(x,a+0.025)-point(x,a-0.025))
                let n = simd_length_squared(normal) > 1e-14 ? simd_normalize(normal) : SIMD3<Float>(x<0 ? -1 : 1,0,0)
                let c = blendPigments(habitat == .yacht ? 0x897B8E : 0xADBED4,habitat == .yacht ? 0xDDC7B5 : 0xFFF8E4,min(1,max(0,0.48+p.y*0.81+n.y*0.24)))
                m.vertex(p,normal:n,u:0,v:0,color:c)
                if j<cols && k<rows {
                    let b = UInt32(j*(rows+1)+k), r = UInt32(rows+1)
                    m.quad(b,b+r,b+1,b+r+1)
                }
            }
        }
        let geometry = m.geometry(), material = SCNMaterial()
        material.lightingModel = .lambert
        material.diffuse.contents = UIColor.white
        material.emission.contents = pigment(0x596074)
        material.emission.intensity = 0.11
        if !UIAccessibility.isReduceMotionEnabled {
            material.shaderModifiers = [.geometry:"""
                #pragma body
                float3 p = _geometry.position.xyz;
                float breath = sin(scn_frame.time*0.12+p.x*4.7+p.z*2.3);
                _geometry.position.y += (p.y+0.38)*0.055*breath;
                _geometry.position.z *= 1.0+0.045*sin(p.x*4.1-scn_frame.time*0.1);
                """]
        }
        geometry.firstMaterial = material
        return geometry
    }

    private static func rainGeometry() -> SCNGeometry {
        var rng = TrailRandom(state:19073), m = ScenicMesh()
        for i in 0..<105 {
            let a = Float.random(in:0..<2 * .pi,using:&rng), r = sqrt(Float.random(in:0...1,using:&rng))
            let center = SIMD3<Float>(cos(a)*r,0,sin(a)*r)
            let delay = Float.random(in:0..<1,using:&rng), speed = Float.random(in:0.72...1.22,using:&rng)
            let h = Float.random(in:0.037...0.075,using:&rng)
            for side: SIMD3<Float> in [[0.0046,0,0],[0,0,0.006]] {
                let b = UInt32(m.vertices.count)
                let head = center+SIMD3<Float>(0.010,h,0)
                let c: UInt32 = i%4 == 0 ? 0xDEF9FA : 0xA9D9E8
                for p in [center-side,center+side,head-side*0.25,head+side*0.25] {
                    m.vertex(p,normal:[0,1,0],u:delay,v:speed,color:c)
                }
                m.quad(b,b+1,b+2,b+3)
            }
        }
        let g = m.geometry(), ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.isDoubleSided = true
        ink.writesToDepthBuffer = false
        ink.shaderModifiers = [.geometry:"""
            #pragma body
            float fall = fract(scn_frame.time*_geometry.texcoords[0].y+_geometry.texcoords[0].x);
            _geometry.position.y += 0.91*(1.0-fall);
            _geometry.position.x -= (fall-0.5)*0.19;
            """]
        g.firstMaterial = ink
        g.boundingBox = (SCNVector3(-1.2,0,-1.1),SCNVector3(1.2,1.04,1.1))
        return g
    }
}
