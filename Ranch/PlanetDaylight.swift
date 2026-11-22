import SceneKit

struct PlanetDaylight {
    static let cycle: TimeInterval = 540
    static let epoch: TimeInterval = {
        let defaults = UserDefaults.standard, key = "planet.firstDawn"
        if let saved = defaults.object(forKey:key) as? Double { return saved }
        let start = Date.timeIntervalSinceReferenceDate
        defaults.set(start,forKey:key)
        return start
    }()
    static var elapsed: TimeInterval { max(0,Date.timeIntervalSinceReferenceDate-epoch) }

    struct Palette: Equatable {
        let zenith, horizon, low, key, ambient, fill: UInt32
        let ambientPower, fillPower, stars: Float

        init(_ zenith: UInt32,_ horizon: UInt32,_ low: UInt32,_ key: UInt32,_ ambient: UInt32,_ fill: UInt32,
             _ ambientPower: Float,_ fillPower: Float,_ stars: Float) {
            self.zenith = zenith; self.horizon = horizon; self.low = low
            self.key = key; self.ambient = ambient; self.fill = fill
            self.ambientPower = ambientPower; self.fillPower = fillPower; self.stars = stars
        }

        func mixed(with b: Palette, by t: Float) -> Palette {
            func ink(_ a: UInt32,_ b: UInt32) -> UInt32 { blendPigments(a,b,t) }
            func mix(_ a: Float,_ b: Float) -> Float { a+(b-a)*t }
            return Palette(ink(zenith,b.zenith),ink(horizon,b.horizon),ink(low,b.low),ink(key,b.key),
                           ink(ambient,b.ambient),ink(fill,b.fill),mix(ambientPower,b.ambientPower),
                           mix(fillPower,b.fillPower),mix(stars,b.stars))
        }
    }

    private static let daylight = Palette(0x68CADB,0xBDEAE1,0xF9E9C9,0xFFF0D1,0xD1E4EF,0xB4D2EC,370,310,0)
    private static let gold = Palette(0x76A9C4,0xFFCD94,0xFFE3AC,0xFFCE8C,0xE1C6C7,0xBCBDE6,345,310,0)
    private static let sunset = Palette(0x666BA3,0xF4A08F,0xFFC292,0xFFA774,0xCEAFCA,0xB3ACDF,345,325,0.11)
    private static let blueHour = Palette(0x353F78,0x9985AA,0xE8B29F,0xECA5AD,0xB4B5D9,0xAAAEE3,310,345,0.48)
    private static let night = Palette(0x142442,0x3E527C,0x7881A2,0x9EAEDC,0x98AACF,0xBDDCFF,260,465,0.91)
    private static let dawn = Palette(0x585C91,0xD49FAE,0xF7CCA4,0xFFCA9A,0xD5BED1,0xB7C6EE,335,330,0.22)
    private static let stops: [(Float,Palette)] = [(0,dawn),(0.065,gold),(0.14,daylight),(0.35,daylight),
        (0.45,gold),(0.505,sunset),(0.555,blueHour),(0.625,night),(0.865,night),(0.935,blueHour),(1,dawn)]

    let sun: SIMD3<Float>
    let palette: Palette

    init(time: TimeInterval, at up: SIMD3<Float>, habitat: Habitat) {
        let noon = simd_normalize(SIMD3<Float>(-0.24,1,0.22))
        let east = simd_normalize(simd_cross(noon,SIMD3<Float>(0.58,0,-0.82)))
        let turn = 2*Float.pi
        let orbit = Float((time/Self.cycle).truncatingRemainder(dividingBy:1))+0.29+Float(habitat.level-1)*0.103
        let angle = orbit*turn
        sun = noon*sin(angle)+east*cos(angle)
        let local = orbit + atan2(simd_dot(up,east),simd_dot(up,noon))/turn
        let hour = local-floor(local)
        let next = Self.stops.firstIndex { $0.0 > hour } ?? Self.stops.count-1
        let (start,a) = Self.stops[max(0,next-1)], (end,b) = Self.stops[next]
        let t = (hour-start)/(end-start)
        palette = a == b ? a : a.mixed(with:b,by:t*t*(3-2*t))
    }
}

/// The sky is one unlit camera-facing draw. Only its palette changes as the planet turns.
final class PlanetSky {
    let node: SCNNode
    private let ink = SCNMaterial()

    init() {
        let plane = SCNPlane(width:1,height:1)
        node = SCNNode(geometry:plane)
        node.position.z = -340
        node.categoryBitMask = 2
        node.castsShadow = false
        node.renderingOrder = -1000
        ink.lightingModel = .constant
        ink.writesToDepthBuffer = false
        ink.readsFromDepthBuffer = false
        let width = 640, height = 900
        if let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                               space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.setFillColor(pigment(0x000001).cgColor)
            ctx.fill(CGRect(x:0,y:0,width:width,height:height))
            var rng = TrailRandom(state:6157)
            for i in 0..<177 {
                let x = CGFloat.random(in:0...640,using:&rng), y = CGFloat.random(in:0...900,using:&rng)
                let s = CGFloat.random(in:0.8...2.7,using:&rng)
                ctx.setFillColor(pigment(i%7 == 0 ? 0xFFFDF6 : 0xB8CBD4).cgColor)
                ctx.fillEllipse(in:CGRect(x:x,y:y,width:s,height:s))
                if i%17 == 0 {
                    ctx.fill(.init(x:x-s,y:y+s*0.32,width:s*3,height:s*0.34))
                    ctx.fill(.init(x:x+s*0.32,y:y-s,width:s*0.34,height:s*3))
                }
            }
            ink.diffuse.contents = ctx.makeImage()
        }
        ink.shaderModifiers = [.surface:"""
            #pragma arguments
            float3 zenith;
            float3 horizon;
            float3 lowerSky;
            float stars;
            float dream;
            float aspect;
            #pragma body
            float h = _surface.diffuseTexcoord.y;
            float3 upper = mix(zenith,horizon,smoothstep(0.0,0.63,h));
            float3 sky = mix(upper,lowerSky,smoothstep(0.48,1.0,h));
            float dust = _surface.diffuse.r;
            if (dream>0.5) {
                float3 top = mix(zenith*0.14,float3(0.011,0.014,0.053),0.76);
                float3 band = mix(float3(0.076,0.14,0.48),horizon*0.46,0.16);
                sky = mix(top,band,smoothstep(0.10,0.38,h));
                sky = mix(sky,mix(float3(0.61,0.47,0.72),lowerSky,0.14),smoothstep(0.30,0.66,h));
                float2 uv = _surface.diffuseTexcoord;
                for (int i=0;i<2;i++) {
                    float2 moon = i==0 ? float2(0.77,0.208) : float2(0.318,0.31);
                    float radius = i==0 ? 0.042 : 0.012;
                    float2 q = (uv-moon)*float2(aspect,1.0)/radius;
                    float d = length(q);
                    float face = 1.0-smoothstep(0.96,1.0,d);
                    float mare = sin(q.x*4.8+sin(q.y*5.8))*cos(q.y*4.2+0.8*sin(q.x*7.1));
                    float crater = smoothstep(-0.11,0.29,mare);
                    crater -= 0.42*(1.0-smoothstep(0.07,0.12,length(q-float2(0.11,-0.45))));
                    crater -= 0.38*(1.0-smoothstep(0.04,0.085,length(q-float2(-0.41,0.12))));
                    float sphere = sqrt(max(0.0,1.0-min(d*d,1.0)));
                    float lit = clamp(0.4+0.47*sphere-0.23*q.x+0.13*q.y,0.18,1.0);
                    sky += float3(0.065,0.073,0.14)*exp(-d*d*0.7);
                    sky = mix(sky,float3(0.94,0.87,0.77)*lit*(0.86+0.14*crater),face);
                }
            }
            _surface.diffuse.rgb = mix(sky,float3(0.88,0.93,1.0),dust*stars);
            """]
        plane.firstMaterial = ink
    }

    func resize(_ bounds: CGRect, fov: CGFloat) {
        guard bounds.height > 0 else { return }
        let h = 2.02*340*tan(fov * .pi/360)
        ink.setValue(NSNumber(value:Float(bounds.width/bounds.height)),forKey:"aspect")
        node.simdScale = [Float(h*bounds.width/bounds.height),Float(h),1]
    }

    func apply(_ p: PlanetDaylight.Palette, habitat: Habitat) {
        func color(_ rgb: UInt32) -> NSValue {
            func linear(_ shift: UInt32) -> Float {
                let c = Float((rgb >> shift)&255)/255
                return c <= 0.04045 ? c/12.92 : pow((c+0.055)/1.055,2.4)
            }
            return NSValue(scnVector3:SCNVector3(linear(16),linear(8),linear(0)))
        }
        ink.setValue(NSNumber(value:habitat == .rift ? 1.0 : 0.0),forKey:"dream")
        let alien = habitat == .dream || habitat == .rift
        ink.setValue(color(alien ? blendPigments(p.zenith,0x595E9B,0.46) : p.zenith),forKey:"zenith")
        ink.setValue(color(alien ? blendPigments(p.horizon,0xBB9DBE,0.32) : p.horizon),forKey:"horizon")
        ink.setValue(color(p.low),forKey:"lowerSky")
        ink.setValue(NSNumber(value:max(p.stars,alien ? 0.23 : 0)),forKey:"stars")
    }
}
