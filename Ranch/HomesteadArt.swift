import SceneKit

extension RanchArt {
    func riftPortalModel() -> SCNNode {
        let root = SCNNode()
        // The split geode frames the membrane from either approach.
        for i in 0..<15 {
            let a = Float(i)/14 * Float.pi*1.68 - 0.34*Float.pi
            let x = cos(a)*1.90, y = 2.14+sin(a)*2.04
            let shard = SCNNode()
            shard.position = .init(x,y,-0.12)
            shard.eulerAngles.z = a - .pi/2
            crystal(shard,i%3 == 0 ? 0x5F507E : 0x352F4E,0,-0.29,0,0.90+0.15*sin(a*5))
            crystal(shard,0xAC89D8,0.14,0.08,0.16,0.41,lean:-0.34)
            root.addChildNode(shard.flattenedClone())
        }
        let veil = SCNPlane(width:3.63,height:4.18)
        let ink = SCNMaterial()
        ink.isDoubleSided = true
        ink.lightingModel = .constant
        ink.diffuse.contents = UIColor.white
        ink.shaderModifiers = [.fragment:"""
        #pragma arguments
        float freedom;
        float motion;
        #pragma transparent
        #pragma body
        float2 p = (_surface.diffuseTexcoord-float2(0.5))*2.0;
        float r = length(p);
        if (r>0.99) discard_fragment();
        float t = scn_frame.time*motion;
        float a = atan2(p.y,p.x);
        float twist = a+3.6*r-0.58*t;
        float eddy = 0.5+0.5*cos(twist*3.0+sin(r*9.0-t)*0.72);
        float crack = abs(sin(3.0*twist+1.6*sin(a*4.0+r*8.0)+0.38*sin(13.0*a)));
        float glow = (1.0-smoothstep(0.0,0.13,crack))*smoothstep(0.10,0.55,r);
        float lip = 1.0-smoothstep(0.02,0.14,abs(r-0.89-0.025*sin(a*9.0+t)));
        float3 c = mix(float3(0.033,0.014,0.105),float3(0.35,0.075,0.55),eddy*r);
        c += (lip+glow*0.82)*mix(float3(0.46,0.54,1.0),float3(1.0,0.65,0.30),freedom);
        c += exp(-r*7.0)*mix(float3(0.69,0.36,1.0),float3(1.0,0.84,0.40),freedom);
        _output.color = float4(c,smoothstep(0.0,0.04,0.99-r));
        """]
        ink.setValue(NSNumber(value:UIAccessibility.isReduceMotionEnabled ? 0 : 1),forKey:"motion")
        ink.setValue(NSNumber(value:0),forKey:"freedom")
        veil.firstMaterial = ink
        let gate = SCNNode(geometry:veil)
        gate.position = .init(0,2.13,0.04); gate.name = "membrane"; gate.castsShadow = false
        root.addChildNode(gate)
        root.simdScale = [1.22,1.22,1.22]
        return root
    }

    func chargeRiftPortal(_ root: SCNNode, ready: Bool) {
        guard let membrane = root.childNode(withName: "membrane", recursively: false) else { return }
        membrane.geometry?.firstMaterial?.setValue(NSNumber(value: ready ? 0.55 : 0.0), forKey: "freedom")
    }
}
