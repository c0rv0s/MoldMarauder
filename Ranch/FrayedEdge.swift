import SceneKit

extension PlanetGarden {
    /// Flat-sided crystal organ pipes with bright cleavages and chilled turquoise feet.
    mutating func dreamColumns(_ variant: Int) {
        let count = [3,7,5][variant%3]
        for j in 0..<count {
            let a = Float(j)*2.40+0.32*Float(variant)
            let reach: Float = j==0 ? 0 : 0.13+0.035*Float(j%3)
            let center = SIMD3<Float>(cos(a)*reach,0,sin(a)*reach)
            let w: Float = j==0 ? 0.121 : 0.067+0.017*Float(j%3)
            let h: Float = j==0 ? (variant%3 == 2 ? 1.24 : 1) : 0.18+0.60*abs(cos(a+Float(variant)))
            let sides = j%2==0 ? 5 : 4
            for k in 0..<sides {
                let t = Float(k)*2 * .pi/Float(sides)+0.17
                let t2 = t+2 * .pi/Float(sides)
                let v = SIMD3<Float>(cos(t),0,sin(t)), u = SIMD3<Float>(cos(t2),0,sin(t2))
                let normal = simd_normalize(v+u)
                let shade = 0.5+0.5*cos(t+Float(j)*0.23)
                let body = blendPigments(0x432B9D,0x8362EB,shade)
                let foot = blendPigments(0x686ED8,0x77E7E6,shade)
                let tip = blendPigments(0x7562CA,0xB5AEF5,shade)
                let rows: [(Float,Float,UInt32)] = [(0,1,foot),(0.09,1,foot),(0.28,0.96,body),(0.91,0.96,body),(1,0.90,tip)]
                let first = UInt32(mesh.vertices.count)
                for (f,r,c) in rows {
                    for d in [v,u] {
                        let bevel = f > 0.95 ? 0.048*d.x : 0
                        let local = center+d*(r*w)+SIMD3<Float>(0,(f+bevel)*h,0)
                        mesh.vertex(anchor+frame.act(local*scale),normal:frame.act(normal),u:0,v:0,color:c)
                    }
                }
                for i in 0..<(rows.count-1) {
                    let k = first+UInt32(2*i)
                    mesh.quad(k,k+2,k+1,k+3)
                }
                recordFooting(from:first,segments:1)
                let cap = UInt32(mesh.vertices.count)
                for d in [SIMD3<Float>.zero,u,v] {
                    let top = center+d*w*0.9+[0,h*(1+0.048*d.x),0]
                    mesh.vertex(anchor+frame.act(top*scale),normal:frame.act([0,1,0]),u:0,v:0,color:tip)
                }
                mesh.indices += [cap,cap+1,cap+2]
                if k==1 {
                    // A narrow mineral inclusion catches the light along one face.
                    let start = center+(v*0.72+u*0.28)*w*1.005
                    branch(start+[0,0.05*h,0],start+[0,h*0.69,0],0.004,0.0015,0x9CBFE6)
                }
            }
        }
        for j in 0..<12 {
            let a = Float(j)*2.40, r = 0.12+0.085*abs(sin(Float(j)*7))
            let base = SIMD3<Float>(cos(a)*r,0.018,sin(a)*r)
            let first = UInt32(mesh.vertices.count)
            let vertices: [SIMD3<Float>] = [[-0.015,0,0],[0,0.036,0.012],[0.018,0,0],[0,0.006,-0.015]]
            for (i,v) in vertices.enumerated() {
                mesh.vertex(anchor+frame.act((base+v)*scale),normal:frame.act([0,1,0]),u:0,v:0,
                            color:i==1 ? 0xDAFFF5 : j%2==0 ? 0x60DEDA : 0x99A0EF)
            }
            mesh.quad(first,first+1,first+3,first+2)
        }
    }
}

extension TrailArea {
    func dreamCurrent(at t: Float) -> TrailPoint {
        let origin = id == 2 ? center+[0,-3.35] : center+[-radius.x*0.32,-radius.y*0.48]
        let bend = 0.19*sin(t*11.4+0.7)+0.07*sin(t*21.8)
        return origin+TrailPoint(radius.x*((id == 0 ? 1.25 : 0.55)*t+bend*min(1,t*6)),
                                 radius.y*(id == 2 ? 1.06 : 0.90)*t)
    }
}

extension RanchArt {
    // Both water surfaces use the same opal colors in linear light.
    static let opalPigments = """
        float3 aqua = float3(0.10,0.81,0.99);
        float3 orchid = float3(0.82,0.29,0.85);
        float3 amber = float3(1.0,0.68,0.26);
        """
    func dreamOcean() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = UIColor.white
        m.specular.contents = pigment(0xB8E8F0); m.shininess = 0.55
        m.shaderModifiers = [.surface:"""
        #pragma arguments
        float flow;
        #pragma body
        \(Self.opalPigments)
        float2 uv = _surface.diffuseTexcoord*float2(6.2831853,3.1415927);
        float3 p = 25.5*float3(sin(uv.y)*cos(uv.x),cos(uv.y),sin(uv.y)*sin(uv.x));
        float t = scn_frame.time*flow;
        float lane = dot(p,float3(0.23,-0.19,0.12))+1.5*sin(p.z*0.20+0.66*sin(p.y*0.25)+t*0.26);
        float drift = lane+1.2*cos(p.x*0.19-p.y*0.10-t*0.22);
        float violet = 0.48+0.44*sin(drift+0.58*sin(lane*2.0-t*0.15));
        float gold = 0.88*smoothstep(0.30,0.96,cos(lane*0.81+sin(p.y*0.27+t*0.21)));
        float3 opal = mix(mix(aqua,orchid,violet),amber,gold);
        float ripple = 0.5+0.5*sin(drift*6.0+1.9*sin(p.x*0.57+p.z*0.62-t*0.55));
        float sheen = 0.10*ripple+0.11*smoothstep(0.91,1.0,ripple);
        opal = mix(opal,float3(0.93,0.94,1.0),sheen);
        _surface.diffuse.rgb = opal*0.37;
        _surface.emission.rgb = opal*0.60;
        """]
        m.setValue(NSNumber(value:UIAccessibility.isReduceMotionEnabled ? 0 : 0.37),forKey:"flow")
        return m
    }

    func dreamDust(_ area: TrailArea) -> SCNNode {
        var mesh = ScenicMesh(painted:true), rng = TrailRandom(state:UInt64(area.id+71))
        for _ in 0..<max(2,Int(34*area.sceneryFraction)) {
            let t = Float.random(in:0.01...0.99,using:&rng)
            let mid = area.dreamCurrent(at:t), offset = Float.random(in:0.55...1.9,using:&rng)
            let p = mid+TrailPoint(offset*(Bool.random(using:&rng) ? 1 : -1),0)
            for _ in 0..<11 {
                let at = p+TrailPoint(Float.random(in:-0.49...0.49,using:&rng),Float.random(in:-0.24...0.24,using:&rng))
                guard area.coastFraction(at:at)<0.98 else { continue }
                let first = UInt32(mesh.vertices.count), r = Float.random(in:0.022...0.068,using:&rng)
                let frame = PlanetSurface.frame(at), base = PlanetSurface.point(at,area.elevation(at:at)+0.048)
                for v: SIMD3<Float> in [[-r,0,0],[0,r*1.4,0],[r,0,0],[0,0,r]] {
                    mesh.vertex(base+frame.act(v),normal:frame.act([0,1,0]),u:0,v:0,color:v.y>0 ? 0xE0FFF3 : 0x65DFCF)
                }
                mesh.indices += [first,first+1,first+3,first+3,first+1,first+2]
            }
        }
        let geo = mesh.geometry(), ink = SCNMaterial()
        ink.lightingModel = .constant; ink.isDoubleSided = true
        geo.firstMaterial = ink
        let node = SCNNode(geometry:geo); node.castsShadow = false
        return node
    }

    func dreamCurrent(_ area: TrailArea) -> SCNNode {
        var ribbon = ScenicMesh()
        let n = 104, width: Float = area.id == 0 ? 0.62 : 0.46
        let rails: [Float] = [-1,-0.65,0,0.65,1]
        for i in 0...n {
            let t = Float(i)/Float(n), p = area.dreamCurrent(at:t)
            let tangent = simd_normalize(area.dreamCurrent(at:t+0.004)-area.dreamCurrent(at:t-0.004))
            let side = TrailPoint(-tangent.y,tangent.x)
            let breath = 0.76+0.23*cos(t*19)+0.11*sin(t*38)+0.044*sin(t*128)
            let coast = area.coastFraction(at:p)
            let taper = min(1,0.12+t*14)*max(0.03,min(1,(1.01-coast)*14))*min(1,0.02+(1-t)*16)
            for edge in rails {
                let q = p+side*edge*(width*breath*taper)
                let normal = PlanetSurface.frame(q).act(SIMD3<Float>(0,1,0))
                ribbon.vertex(PlanetSurface.point(q,area.elevation(at:q)+0.068),normal:normal,u:(edge+1)/2,v:t)
            }
            if i<n {
                for k in 0..<(rails.count-1) {
                    let k = UInt32(i*rails.count+k), stride = UInt32(rails.count)
                    ribbon.quad(k,k+stride,k+1,k+stride+1)
                }
            }
        }
        let m = SCNMaterial()
        m.lightingModel = .constant; m.isDoubleSided = true; m.writesToDepthBuffer = false
        m.shaderModifiers = [.fragment:"""
        #pragma arguments
        float flow;
        #pragma transparent
        #pragma body
        \(Self.opalPigments)
        float2 uv = _surface.diffuseTexcoord;
        float t = scn_frame.time*flow;
        float eddy = sin(uv.y*33.0-t+sin(uv.x*7.0+uv.y*45.0-t));
        float hot = smoothstep(0.15,0.92,sin(uv.y*17.0-0.4*t+eddy*0.35));
        float3 c = mix(aqua,orchid,0.47+0.42*eddy);
        c = mix(c,amber,hot*0.78);
        float line = 1.0-smoothstep(0.0,0.05,abs(uv.x-0.50-0.27*eddy));
        float fringe = sin(uv.y*260.0+2.0*sin(uv.y*71.0))*0.06;
        float bank = 1.0-smoothstep(0.41,0.99,abs(uv.x*2.0-1.0)+fringe);
        float filaments = pow(max(0.0,sin(uv.x*25.0+eddy*2.4+uv.y*25.0)),9.0);
        c = mix(c,float3(0.94,0.91,1.0),filaments*0.19);
        _output.color = float4(c+line*0.24,bank*(0.85+line*0.14));
        """]
        m.setValue(NSNumber(value:UIAccessibility.isReduceMotionEnabled ? 0 : 0.34),forKey:"flow")
        let geo = ribbon.geometry(); geo.firstMaterial = m
        let node = SCNNode(geometry:geo); node.name = "dreamcurrent"; node.castsShadow = false
        return node
    }
}
