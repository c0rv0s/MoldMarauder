import SceneKit

extension PlanetGarden {
    mutating func fanTree(_ variant: Int) {
        for i in 0..<(4+variant%2) {
            let angle = Float(i)*2.40+Float(variant)*0.30
            let d = SIMD3<Float>(cos(angle),0,sin(angle))
            let bend = SIMD3<Float>(-d.z,0,d.x)
            let root = d*0.036, elbow = d*0.067+bend*0.048+[0,0.31,0]
            let fork = d*0.12-bend*0.035+[0,0.61,0]
            branch(root,elbow,0.038,0.024,0x9E3042,planted:true)
            branch(elbow,fork,0.025,0.015,0xA22C40)
            for side: Float in [-1,1] {
                let reach = d*(0.20+0.07*cos(angle))+bend*(side*0.09)
                let tip = reach+[0,0.88+0.09*sin(angle),0]
                branch(fork,tip,0.015,0.007,0xAD2B42)
                bulb(tip,[0.16,0.054,0.14],i%2 == 0 ? 0xC5304E : 0xDF475D,sides:9,rings:4)
                for bud in 0..<3 {
                    let a = Float(bud)*2.4+angle
                    bulb(tip+[0.1*cos(a),0.018,0.094*sin(a)],[0.078,0.043,0.078],0xD83C53,sides:6,rings:3)
                }
            }
        }
    }

    mutating func pileTuft(_ hue: UInt32, length: Float) {
        for i in 0..<4 {
            let a = Float(i)*2.4, foot = SIMD3<Float>(0.11*cos(a),0,0.10*sin(a))
            let tip = foot+[0.08+0.045*cos(a),length*(1+0.24*sin(a)),0.036*sin(a)]
            leaf(from:foot,to:tip,width:0.023,tone:blendPigments(hue,0xFEEDD7,0.16+0.12*cos(a)))
        }
    }

    mutating func velvetSpire(_ variant: Int) {
        let tones: [UInt32] = [0xF3A5C2,0xBE9CCC,0xEBAE92]
        let hue = tones[variant%3], lean = Float(variant-1)*0.11
        let ringspec: [(Float,Float,UInt32)] = [(0.94,0,hue),(1,0.11,hue),(0.90,0.54,hue),
            (0.84,0.80,hue),(0.69,0.92,hue),(0.42,0.98,hue),(0.01,1,hue)]
        rings(.zero,[0.20,1,0.19],ringspec,sides:14,rough:0.06,planted:true)
        bulb([0.21+lean,0.32,0.045],[0.13,0.42,0.13],tones[(variant+1)%3],sides:11,rings:8,lean:0.13)
        if variant == 2 {
            let elbow = SIMD3<Float>(-0.24,0.66,0.03), tip = SIMD3<Float>(-0.40,0.81,0.04)
            branch([-0.06,0.47,0],elbow,0.063,0.045,hue)
            branch(elbow,tip,0.045,0.034,hue)
            bulb(tip,[0.14,0.13,0.13],0xF2BB96,sides:10,rings:5)
        }
        for i in 0..<116 {
            let a = Float(i)*2.39996, t = Float(i)/116
            let r: Float = 0.187*(1-0.22*t)*min(1,sqrt(max(0,(1-t)*8)))
            let foot = SIMD3<Float>(cos(a)*r,0.04+t*0.95,sin(a)*r)
            leaf(from:foot,to:foot+[0.025*cos(a)+0.017,0.041,0.025*sin(a)],width:0.009,
                 tone:blendPigments(hue,0xFFE4CD,0.20+0.16*cos(a)))
        }
    }
}

extension RanchArt {
    func textileOrSaltGround(_ habitat: Habitat) -> SCNMaterial {
        let ink = material(0xFFFFFF).copy() as! SCNMaterial
        if habitat == .saltern {
            ink.shaderModifiers = [.surface:"""
                #pragma body
                float2 p = _surface.diffuseTexcoord * 1.25;
                float2 cell = floor(p), f = fract(p);
                float first = 10.0, second = 10.0;
                for (int y = -1; y <= 1; ++y) {
                    for (int x = -1; x <= 1; ++x) {
                        float2 n = float2(x,y), id = cell+n;
                        float2 jitter = fract(sin(float2(dot(id,float2(12.3,47.8)),dot(id,float2(63.1,25.4))))*4375.1);
                        float d = length(n+0.25+jitter*0.5-f);
                        second = min(second,max(first,d));
                        first = min(first,d);
                    }
                }
                float crack = 1.0-smoothstep(0.0,0.045,second-first);
                _surface.diffuse.rgb *= 1.0-crack*0.19;
                """]
        } else {
            ink.shaderModifiers = [.surface:"""
                #pragma body
                float2 p = _surface.diffuseTexcoord;
                float comb = 0.42*sin(p.y*1.65)+0.13*sin(p.x*2.9+p.y);
                float2 fibre = float2(p.x+comb+p.y*0.25,p.y)*float2(17.0,9.0);
                float noise = fract(sin(dot(floor(fibre),float2(19.3,73.7)))*4716.1);
                float nap = smoothstep(0.68,0.99,fract(fibre.x+noise*0.37))*(1.0-fract(fibre.y));
                _surface.diffuse.rgb *= 0.91+0.11*noise+0.25*nap;
                """]
        }
        return ink
    }
}
