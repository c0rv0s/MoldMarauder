import SceneKit

extension RanchArt {
    func brambleBee(_ body: SCNNode, _ neck: SCNNode) {
        let honey: UInt32 = 0xF6B43F, cocoa: UInt32 = 0x53384A
        let abdomen = characterJoint(body,0,1.02,-0.13)
        let stripes = KeeperSculpt.surface(rows:32,sides:48) { a,t in
            let r = pow(max(0.0001,sin(.pi*t)),0.66) * (0.82+0.22*t)
            return [sin(a)*r*0.48,-cos(a)*r*0.43,(t-0.5)*1.38]
        } color: { _,t in
            switch t {
            case 0.16..<0.26,0.42..<0.53,0.69..<0.81: 0x53384A
            default: 0xF6B43F
            }
        }
        node(stripes,0xFFFFFF,on:abdomen)
        oval(body,0xE79A30,0,1.26,0.12,0.43,0.33,0.41)
        let head = characterJoint(neck,0,0.20,0.26)
        oval(head,honey,0,0,0,0.49,0.44,0.41)
        oval(head,0xFFDC84,0,-0.085,0.29,0.33,0.23,0.13)
        characterEyes(head,y:0.042,z:0.363,spread:0.18,radius:0.102)
        characterSmile(characterJoint(head,0,-0.128,0.418),width:0.10)
        for side: Float in [-1,1] {
            let stalk: [SIMD3<Float>] = [[side*0.18,0.35,0.025],[side*0.22,0.48,0.05],[side*0.34,0.57,0.09],[side*0.38,0.54,0.12]]
            tendril(head,cocoa,points:stalk,radii:[0.039,0.031,0.027,0.022])
            oval(head,cocoa,side*0.38,0.54,0.12,0.058,0.058,0.055)
            let hinge = characterJoint(body,side*0.24,1.36,-0.07)
            hinge.name = side < 0 ? "leftBeeWing" : "rightBeeWing"
            for i in 0..<2 {
                let wing = characterJoint(hinge,0,0,Float(i) * -0.12)
                wing.eulerAngles.z = -side*(i == 0 ? 0.90 : 1.48)
                wing.eulerAngles.x = i == 0 ? -0.38 : -0.63
                let len: Float = i == 0 ? 0.82 : 0.57
                let membrane = oval(wing,0xD6F6ED,0,len*0.49,0,0.16,len*0.51,0.043,gloss:true)
                let glass = material(0xCDEFEA,gloss:true).copy() as! SCNMaterial
                glass.transparency = 0.80
                membrane.geometry?.firstMaterial = glass
                characterLine(wing,0x81B7BA,[[0,0.04,0.025],[0.025,len*0.39,0.049],[0,len*0.84,0.027]],0.012)
                for s: Float in [-1,1] {
                    characterLine(wing,0x9ACAC6,[[0,len*0.40,0.044],[s*0.096,len*0.57,0.034],[s*0.105,len*0.69,0.017]],0.009)
                }
            }
            hinge.eulerAngles.z = side*0.12
            characterSway(hinge,by:CGFloat(side)*0.98,duration:0.115)
            tendril(body,cocoa,points:[[side*0.38,1.00,-0.20],[side*0.50,0.82,-0.28],[side*0.53,0.75,-0.37]],radii:[0.041,0.038,0.022])
        }
        let sting = node(SCNCone(topRadius:0,bottomRadius:0.077,height:0.20),cocoa,at:.init(0,1.01,-0.87),on:body)
        sting.eulerAngles.x = -.pi/2
    }

    func bananaBuddy(_ body: SCNNode) {
        let fruit = KeeperSculpt.surface(rows:44,sides:48) { a,t in
            let r = 0.075 + 0.39*pow(max(0,sin(t * .pi)),0.74)
            let ridge = 1+0.044*cos(5*a+0.55)
            return [0.31*t*t - 0.11*sin(t * .pi) + sin(a)*r*ridge, 0.52+1.60*t,
                    0.09*t*t+cos(a)*r*ridge*0.82]
        } color: { a,t in
            let rib = pow((1+cos(5*a+0.55))*0.5,7)
            return blendPigments(0xFFD44D,0xECA735,0.39*rib+0.17*(1-t))
        }
        node(fruit,0xFFFFFF,on:body)
        let stalk = box(body,0x9F773C,0.336,2.19,0.10,0.14,0.21,0.15,bevel:0.04)
        stalk.eulerAngles.z = -0.32
        box(stalk,0x624B37,0,0.099,0,0.14,0.044,0.15,bevel:0.015)
        let face = characterJoint(body,-0.035,1.449,0)
        characterEyes(face,y:0,z:0.359,spread:0.17,radius:0.074,cheeks:0xEBA56C)
        characterSmile(characterJoint(face,0,-0.116,0.389),width:0.108)
        for (x,y,z) in [(Float(0.13),Float(1.79),Float(0.30)),(0.17,1.84,0.27),(-0.30,0.96,0.23)] {
            oval(body,0xC88C46,x,y,z,0.019,0.024,0.015)
        }
        for side: Float in [-1,1] {
            let peel = characterLeaf(body,base:[side*0.26,0.89,-0.10],length:0.59,width:0.147,bend:-0.17,
                                     tint:0xFFDF69,midrib:0xFFF0B1,angle:-side*0.80)
            characterSway(peel,by:CGFloat(side)*0.09,duration:1.18)
            oval(body,0x408E81,side*0.084,1.02,0.322,0.102,0.073,0.054).eulerAngles.z = side*0.35
        }
        oval(body,0x296B6B,0,1.022,0.361,0.047,0.051,0.041)
    }

    func babyBokChoy(_ body: SCNNode) {
        let bulb = KeeperSculpt.surface(rows:36,sides:48) { a,t in
            let r = (0.55-0.21*t)*pow(max(0.001,sin(t * .pi)),0.54)*(1+0.055*cos(a*5))
            return [sin(a)*r,0.43+1.14*t,cos(a)*r*0.85]
        } color: { a,t in
            blendPigments(0xF1EFC9,0x9AC97F,0.58*t+0.10*cos(a*5))
        }
        node(bulb,0xFFFFFF,on:body)
        for i in 0..<7 {
            let a = Float(i)*2 * .pi/7
            let stem = characterJoint(body,sin(a)*0.15,1.20,cos(a)*0.10)
            stem.eulerAngles.y = a
            stem.eulerAngles.x = i % 2 == 0 ? 0.27 : 0.58
            let tall: Float = i == 3 || i == 5 ? 1.11 : 0.83
            let leaf = characterLeaf(stem,base:[0,0,0],length:tall,width:i.isMultiple(of:2) ? 0.235 : 0.19,bend:0.25,
                                     tint:[0x4B985C,0x367D55,0x68AC62][i%3],midrib:0xB2D991,angle:0.16*sin(a))
            characterLine(leaf,0xBDD98F,[[0,0.06,0.013],[0,tall*0.34,0.092],[0,tall*0.65,0.151],[0,tall*0.88,0.216]],0.018)
            for side: Float in [-1,1] {
                characterLine(leaf,0x91C580,[[0,tall*0.37,0.088],[side*0.080,tall*0.44,0.104],[side*0.16,tall*0.57,0.13]],0.011)
            }
            characterSway(stem,by:CGFloat(sin(a))*0.09,duration:1.12+Double(i)*0.05)
        }
        characterEyes(body,y:1.08,z:0.357,spread:0.153,radius:0.060,iris:0x375E46,cheeks:0xDDAB88)
        characterSmile(characterJoint(body,0,0.967,0.404),0x467153,width:0.088)
    }
}

extension RanchArt {
    func moonlitMummy(_ body: SCNNode, _ neck: SCNNode) {
        func wrappings(_ parent: SCNNode, _ center: SIMD3<Float>, size: SIMD3<Float>, turns: Float) {
            let mesh = KeeperSculpt.surface(rows:100,sides:64) { a,t in
                let lat = (t-0.5)*Float.pi
                let weave = turns*t + a/(2 * .pi) + 0.13*sin(a*2+3*t)
                let edge = weave - floor(weave)
                let ridge = 1 + 0.019*sin(edge * .pi)
                return [sin(a)*cos(lat)*ridge, sin(lat), cos(a)*cos(lat)*ridge] * size
            } color: { a,t in
                let weave = turns*t + a/(2 * .pi) + 0.13*sin(a*2+3*t)
                let edge = weave-floor(weave)
                let linen: UInt32 = Int(floor(weave)).isMultiple(of:2) ? 0xF3DDB5 : 0xE0CAAA
                return blendPigments(linen,0xA58C81,0.50*max(0,1-edge*8))
            }
            node(mesh,0xFFFFFF,at:SCNVector3(center),on:parent)
        }
        wrappings(body,[0,1.03,0],size:[0.40,0.50,0.33],turns:6)
        let head = characterJoint(neck,0,0.37,0)
        wrappings(head,.zero,size:[0.52,0.46,0.45],turns:7)
        oval(head,0x43394E,0,0.012,0.377,0.382,0.149,0.107)
        for side: Float in [-1,1] {
            oval(head,0x98EFCE,side*0.17,0.028,0.47,0.063,0.079,0.021,glow:true)
            oval(head,0xFFF6D6,side*0.17-0.014,0.055,0.492,0.019,0.020,0.009)
        }
        characterSmile(characterJoint(head,0,-0.19,0.409),0x796050,width:0.087)
        let seal = oval(body,0xCE9A4D,0,1.20,0.335,0.092,0.115,0.025)
        oval(seal,0x69BDB2,0,0,0.61,0.56,0.61,0.58,gloss:true)
        let ribbon = characterJoint(body,-0.28,1.22,-0.21)
        let trail = characterLeaf(ribbon,base:[0,0,0],length:0.59,width:0.083,bend:-0.34,
                                  tint:0xF0D8AD,midrib:0xDFBD91,angle:2.14)
        characterSway(trail,by:0.16,duration:0.95)
    }
}
