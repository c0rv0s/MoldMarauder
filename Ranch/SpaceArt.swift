import SceneKit
import UIKit
import simd

enum SpaceArt {
    static func starfield(_ colors: [UInt32], rng: inout TrailRandom) -> UIImage {
        let size = CGSize(width:640,height:896)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size:size,format:format).image { ctx in
            let cg = ctx.cgContext
            let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors.map { pigment($0).cgColor } as CFArray,locations:[0,0.55,1])!
            cg.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:size.width*0.25,y:size.height),options:[.drawsAfterEndLocation])
            for i in 0..<520 {
                let x = CGFloat.random(in:0...size.width,using:&rng), y = CGFloat.random(in:0...size.height,using:&rng)
                let r = CGFloat.random(in:0.45...1.5,using:&rng)
                cg.setFillColor(pigment(i%5 == 0 ? 0xFFD9BD : 0xDBEDFF,alpha:.random(in:0.32...0.96,using:&rng)).cgColor)
                cg.fillEllipse(in:CGRect(x:x,y:y,width:r*2,height:r*2))
                if i%41 == 0 {
                    cg.fillEllipse(in:CGRect(x:x-r*1.6,y:y+r*0.72,width:r*5.2,height:r*0.53))
                    cg.fillEllipse(in:CGRect(x:x+r*0.72,y:y-r*1.6,width:r*0.53,height:r*5.2))
                }
            }
        }
    }

    static func asteroid(_ variant: Int, art: RanchArt) -> SCNNode {
        let root = SCNNode(), stone = [UInt32(0xB99483),0x817E9B,0xAA7882][variant]
        art.node(RanchArt.rockTemplates[variant].copy() as! SCNGeometry,stone,on:root)
        for i in 0..<4 {
            let angle = Float(i)*1.65+Float(variant), y = 0.38*sin(angle*2)
            let normal = simd_normalize(SIMD3<Float>(cos(angle),y,sin(angle)))
            let rim = art.hoop(root,blendPigments(stone,0x443C57,0.25),i == 0 ? 0.26 : 0.16,0.037,0,0,0)
            rim.simdPosition = normal*0.97
            rim.simdOrientation = simd_quatf(from:[0,1,0],to:normal)
            let pit = art.oval(root,blendPigments(stone,0x393951,0.54),0,0,0,i == 0 ? 0.24 : 0.15,0.035,i == 0 ? 0.24 : 0.15)
            pit.simdPosition = rim.simdPosition
            pit.simdOrientation = rim.simdOrientation
        }
        return root.flattenedClone()
    }

    static func dust(from start: SIMD3<Float>, to end: SIMD3<Float>, height: Float, rng: inout TrailRandom) -> SCNNode {
        var mesh = ScenicMesh()
        for i in 0..<1100 {
            let f = Float.random(in:-0.1...1.1,using:&rng)
            let angle = Float.random(in:0...2 * .pi,using:&rng)
            let offset = Float.random(in:5...62,using:&rng)
            let p = start+(end-start)*f+[0,height+cos(angle)*offset,sin(angle)*offset]
            let length = Float.random(in:0.10...0.90,using:&rng)
            let half = Float.random(in:0.015...0.066,using:&rng)
            let base = UInt32(mesh.vertices.count)
            for v: SIMD3<Float> in [[-length,0,0],[0,-half,0],[length*0.18,0,0],[0,half,0]] {
                mesh.vertex(p+v,normal:[0,0,1],u:0,v:0,color:i%7 == 0 ? 0xFFDEAB : 0xACCDE7)
            }
            mesh.indices += [base,base+1,base+2,base,base+2,base+3]
        }
        let n = SCNNode(geometry:mesh.geometry())
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.isDoubleSided = true
        n.geometry?.firstMaterial = m
        n.castsShadow = false
        return n
    }

    private static func haze(_ size: CGSize, draw: (CGContext,CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size:size,format:format).image { draw($0.cgContext,size) }
    }

    private static func halo(_ cg: CGContext, at p: CGPoint, radius: CGFloat, tone: UInt32, alpha: CGFloat) {
        let colors = [pigment(tone,alpha:alpha).cgColor,pigment(tone,alpha:alpha*0.40).cgColor,pigment(tone,alpha:0).cgColor]
        let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,locations:[0,0.44,1])!
        cg.drawRadialGradient(gradient,startCenter:p,startRadius:0,endCenter:p,endRadius:radius,options:[])
    }

    private static func sprite(_ image: UIImage, width: CGFloat, height: CGFloat) -> SCNNode {
        let geometry = SCNPlane(width:width,height:height)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.blendMode = .add
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        geometry.firstMaterial = material
        let n = SCNNode(geometry:geometry)
        n.constraints = [SCNBillboardConstraint()]
        n.castsShadow = false
        n.renderingOrder = 2
        return n
    }

    static func clouds(rng: inout TrailRandom) -> [SCNNode] {
        [UInt32(0x7765F0),0xD765B4,0x38989F].map { color in
            let image = haze(CGSize(width:256,height:192)) { cg, _ in
                for i in 0..<90 {
                    let t = CGFloat.random(in:0...1,using:&rng)
                    let p = CGPoint(x:49+t*158+CGFloat.random(in:-13...13,using:&rng),
                                    y:97+sin(t*6.1)*24+CGFloat.random(in:-23...23,using:&rng))
                    let r = CGFloat.random(in:10...44,using:&rng)
                    halo(cg,at:p,radius:r,tone:i%7 == 0 ? 0xE8B4F4 : color,alpha:i%7 == 0 ? 0.19 : 0.24)
                }
            }
            return sprite(image,width:42,height:31.5)
        }
    }

    static func comet(heading: SIMD3<Float>) -> (node: SCNNode, wake: SCNNode) {
        let root = SCNNode()
        root.simdOrientation = simd_quatf(from:[1,0,0],to:simd_normalize(heading))
        let nucleus = SCNNode(geometry:cometNucleus)
        nucleus.simdScale = [0.35,0.27,0.31]
        nucleus.eulerAngles = .init(0.31,-0.48,0.16)
        nucleus.castsShadow = false
        root.addChildNode(nucleus)

        let wake = SCNNode()
        let glow = SCNNode(geometry:cometWake)
        glow.position.x = -5.9
        glow.castsShadow = false
        glow.renderingOrder = 2
        wake.addChildNode(glow)
        root.addChildNode(wake)
        return (root,wake)
    }

    private static let cometNucleus: SCNGeometry = {
        let rock = RanchArt.carvedRock(variant:3)
        let ice = SCNMaterial()
        ice.lightingModel = .blinn
        ice.diffuse.contents = pigment(0x566E84)
        ice.specular.contents = pigment(0x7DAFC2)
        ice.shininess = 0.22
        ice.shaderModifiers = [.surface: """
            float iceHash(float2 p) {
                return fract(sin(dot(p,float2(61.7,257.9)))*43758.54);
            }
            float iceGrain(float2 p) {
                float2 i = floor(p);
                float2 f = smoothstep(0.0,1.0,fract(p));
                return mix(mix(iceHash(i),iceHash(i+float2(1,0)),f.x),
                           mix(iceHash(i+float2(0,1)),iceHash(i+float2(1,1)),f.x),f.y);
            }
            #pragma body
            float2 uv = _surface.diffuseTexcoord;
            float frost = smoothstep(0.43,0.73,0.73*iceGrain(uv*float2(8,6))+0.27*iceGrain(uv*25.0));
            _surface.diffuse.rgb = mix(float3(0.12,0.17,0.24),float3(0.50,0.69,0.74),frost);
            _surface.emission.rgb += float3(0.07,0.14,0.19)*frost;
            """]
        rock.firstMaterial = ice
        return rock
    }()

    private static let cometWake: SCNPlane = {
        let plane = SCNPlane(width:14.6,height:5.4)
        let glow = SCNMaterial()
        glow.lightingModel = .constant
        glow.blendMode = .add
        glow.isDoubleSided = true
        glow.writesToDepthBuffer = false
        glow.shaderModifiers = [.fragment: """
            #pragma transparent
            float cometGlow(float x) { return exp(-x*x); }
            float cometNoise(float2 p) { return fract(sin(dot(p,float2(127.1,311.7)))*43758.54); }
            #pragma body
            float2 uv = _surface.diffuseTexcoord;
            float x = (1.0-uv.x)*14.6-1.4;
            float y = (uv.y-0.5)*5.4;
            float t = clamp(x/13.2,0.0,1.0);
            float phase = scn_frame.time;
            float tail = smoothstep(-0.25,0.20,x)*(1.0-smoothstep(0.34,1.0,t));

            float ripple = 0.11*t*sin(x*2.1-phase*1.9);
            float ion = cometGlow((y+0.25*t+ripple)/(0.13+0.30*t));
            float filament = cometGlow((y+0.43*t-ripple)/(0.045+0.07*t));
            float fan = y-0.86*t*t+0.10*t*sin(x*0.74);
            float dust = cometGlow(fan/(0.25+t*0.87))*(0.78+0.22*sin(fan*(18.0-6.0*t)+0.9*sin(x*0.64)));
            float mist = cometGlow((y-0.12*t)/(0.40+0.77*t));
            float2 grain = float2(x-phase*0.8,y)*float2(11.0,19.0);
            float2 cell = floor(grain);
            float fleck = step(0.95,cometNoise(cell))*cometGlow(length(fract(grain)-0.5)/0.17)*mist;

            float3 color = tail*(float3(0.16,0.47,0.93)*ion*(0.85-0.48*t)
                              + float3(0.36,0.63,0.94)*filament*0.30
                              + float3(0.57,0.38,0.29)*dust*(0.65-0.28*t)
                              + float3(0.14,0.21,0.43)*mist*0.51
                              + float3(0.73,0.87,1.0)*fleck*0.70);
            float coma = cometGlow(length(float2(x/0.82,y/0.64)));
            float inner = cometGlow(length(float2(x/0.39,y/0.32)));
            color += float3(0.20,0.51,0.77)*coma + float3(0.42,0.71,0.77)*inner;
            color *= smoothstep(0.0,0.07,min(uv.y,1.0-uv.y))*smoothstep(0.0,0.025,1.0-uv.x);
            _output.color = float4(color,clamp(max(color.r,max(color.g,color.b)),0.0,1.0));
            """]
        plane.firstMaterial = glow
        return plane
    }()

    static func saucer(_ art: RanchArt) -> SCNNode {
        let root = SCNNode()
        art.oval(root,0x544B76,0,0,0,1.63,0.36,1.16)
        art.oval(root,0xE6A46C,0,0.16,0,1.80,0.24,1.26)
        art.oval(root,0x70ADC2,0,0.39,0,0.90,0.31,0.72)
        art.oval(root,0xA8DE9E,0,0.68,0.16,0.38,0.37,0.33)
        for x: Float in [-0.14,0.14] { art.oval(root,0x42364E,x,0.72,0.45,0.071,0.096,0.042) }
        let glass = art.oval(root,0xADF3EA,0,0.62,0,0.78,0.59,0.64,gloss:true)
        glass.opacity = 0.30; glass.castsShadow = false
        for i in 0..<10 {
            let a = Float(i)*0.62832
            art.oval(root,0xC0FFEE,cos(a)*1.66,0.18,sin(a)*1.14,0.088,0.068,0.088,glow:true)
        }
        art.oval(root,0x77E4EC,-1.41,-0.10,0,0.49,0.115,0.23,glow:true)
        root.eulerAngles.z = 0.12
        return root
    }

    static func sun(_ art: RanchArt) -> SCNNode {
        let root = SCNNode()
        let hazeImage = haze(CGSize(width:256,height:256)) { cg,_ in
            halo(cg,at:CGPoint(x:128,y:128),radius:128,tone:0xFF9949,alpha:0.90)
            halo(cg,at:CGPoint(x:128,y:128),radius:98,tone:0xFFBE54,alpha:1)
        }
        root.addChildNode(sprite(hazeImage,width:127,height:127))
        let disk = art.oval(root,0xFFD077,0,0,0,29,29,29)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = pigment(0xFFCC6C)
        m.shaderModifiers = [.surface: """
            #pragma body
            float2 uv = _surface.diffuseTexcoord * float2(24.0,16.0);
            float f = sin(uv.x*2.0+2.4*sin(uv.y+scn_frame.time*0.28))*sin(uv.y*2.8+sin(uv.x));
            _surface.diffuse.rgb = mix(float3(1.0,0.37,0.08),float3(1.0,0.80,0.36),0.56+0.30*f);
            """]
        disk.geometry?.firstMaterial = m
        disk.castsShadow = false
        for i in 0..<4 {
            let a = Float(i)*1.57
            let loop = art.hoop(root,0xFFAB57,4.4,0.47,cos(a)*27,sin(a)*27,0,glow:true)
            loop.eulerAngles.x = 1.1
        }
        return root
    }
}
