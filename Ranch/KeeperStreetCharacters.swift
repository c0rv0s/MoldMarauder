import SceneKit

extension RanchArt {
    func alleyCat(_ body: SCNNode, _ neck: SCNNode) {
        let (hoodie,_,pink) = KeeperOutfit.cat.colors
        let fur: UInt32 = 0x2B2731, white: UInt32 = 0xF6F1EA, ink: UInt32 = 0x141218, yellow: UInt32 = 0xF7C23A
        let rib = blendPigments(hoodie,white,0.12)
        keeperForm(body,hoodie,[[0.63,0.37,0.29,0],[0.69,0.38,0.30,0],[0.90,0.33,0.26,0],
                                [1.12,0.31,0.24,0],[1.26,0.34,0.25,0],[1.34,0.16,0.15,0]],roundness:0.85,detail:3)
        oval(body,white,0,0.61,0,0.31,0.05,0.24)
        oval(body,rib,0,0.66,0,0.385,0.05,0.30)
        // A painted tag across the chest, and a taped X on the other side.
        func chest(_ x: Float, _ y: Float) -> SIMD3<Float> { [x,y,0.262*sqrt(max(0,1-pow(x/0.33,2)))+0.006] }
        for (tint,radius,inset) in [(pink,Float(0.030),Float(-0.006)),(yellow,0.020,0)] {
            for stroke in [[(-0.24,1.02),(-0.17,1.07),(-0.20,0.94),(-0.11,0.99)],[(-0.09,1.06),(-0.05,0.93),(0.0,1.04),(0.03,0.94)]] {
                characterLine(body,tint,stroke.map { chest(Float($0.0),Float($0.1))+[0,0,inset] },radius)
            }
        }
        let patch = characterJoint(body,0.17,0.97,0.25)
        patch.eulerAngles.y = 0.5
        for slope: Float in [-0.8,0.8] { box(patch,yellow,0,0,0,0.04,0.15,0.014,bevel:0.006).eulerAngles.z = slope }
        box(patch,pink,0,0,0.008,0.03,0.03,0.012,bevel:0.004)

        let tail = characterJoint(body,0.08,0.74,-0.24)
        let curl = KeeperSculpt.sweep([[0,0,0],[0.22,-0.14,-0.20],[0.52,0.10,-0.30],[0.50,0.42,-0.24]],rows:44,sides:18,radius: { t in
            let r = 0.068 - 0.010*t
            return [r,r] * sqrt(max(0.001,1-pow(t,10)))
        }, color: { _,t in t > 0.3 && sin(t * .pi * 7) > 0.75 ? pink : fur })
        node(curl,0xFFFFFF,on:tail)
        characterSway(tail,by:0.16,duration:0.83)

        let head = characterJoint(neck,0,0.30,0)
        keeperForm(head,fur,[[-0.28,0.05,0.05,0.04],[-0.24,0.22,0.19,0.04],[-0.15,0.34,0.27,0.03],[-0.02,0.37,0.29,0.02],
                             [0.12,0.35,0.28,0.01],[0.24,0.28,0.23,0],[0.30,0.14,0.13,0],[0.32,0.02,0.02,0]],detail:4)
        oval(head,hoodie,0,0.06,-0.10,0.50,0.47,0.38)
        let rim = hoop(head,hoodie,0.33,0.075,0,0.03,0.22)
        rim.eulerAngles.x = .pi/2
        rim.scale = .init(1.1,1,0.98)
        for side: Float in [-1,1] {
            let ear = characterJoint(head,side*0.25,0.34,-0.10)
            ear.eulerAngles = .init(-0.12,0,-side*0.22)
            let cone = KeeperSculpt.surface(rows:24,sides:28) { a,t in
                let w = sqrt(max(0.0004,1-pow(t,2.2)))*(1-0.55*t)
                return [sin(a)*0.20*w,0.56*t,cos(a)*0.12*w]
            } color: { a,_ in sin(a)*side > 0 ? pink : blendPigments(pink,0xB0185A,0.18) }
            node(cone,0xFFFFFF,on:ear)
            box(ear,ink,side*0.04,0.26,0.085,0.034,0.10,0.012,bevel:0.008)
            oval(ear,ink,side*0.035,0.36,0.068,0.017,0.017,0.008)
            for (i,lift) in [Float(0),0.07,-0.06].enumerated() {
                oval(head,pink,side*(0.40+Float(i)*0.03),-0.13+lift,0.06-Float(i)*0.03,0.075,0.065,0.07)
            }
            // Grumpy almond eyes under a slanted lid and a pink slash of a brow.
            let eye = characterJoint(head,side*0.14,0.03,0.255)
            eye.eulerAngles.y = side*0.3
            oval(eye,0xCDE23C,0,0,0,0.095,0.08,0.045,gloss:true)
            oval(eye,ink,-side*0.012,-0.01,0.03,0.028,0.055,0.018)
            oval(eye,0xFFFBEA,-0.035,-0.025,0.040,0.013,0.013,0.008)
            let lid = characterJoint(eye,0,0.028,0)
            lid.eulerAngles.z = side*0.42
            oval(lid,fur,0,0.05,0.004,0.13,0.06,0.058)
            characterLine(lid,ink,(0...8).map { i in
                let x = Float(i)/4-1
                return [x*0.10,-0.008,0.006+0.044*sqrt(max(0,1-x*x))]
            },0.011)
            characterLine(head,pink,[[side*0.06,0.12,0.30],[side*0.15,0.15,0.29],[side*0.23,0.20,0.24]],0.02)
            let blush = oval(head,pink,side*0.23,-0.10,0.205,0.07,0.045,0.03)
            blush.eulerAngles.y = side*0.6
        }
        oval(head,white,0,-0.125,0.235,0.17,0.10,0.09)
        oval(head,pink,0,-0.06,0.325,0.03,0.022,0.02,gloss:true)
        characterLine(head,ink,[[-0.042,-0.172,0.315],[0,-0.150,0.326],[0.042,-0.172,0.315]],0.008)
        let skull = characterJoint(head,0.37,0.20,0.13)
        skull.eulerAngles.y = 0.95
        oval(skull,pink,0,0,0,0.075,0.075,0.016)
        for x: Float in [-0.024,0.024] { oval(skull,ink,x,0.008,0.013,0.016,0.019,0.006) }
        for x: Float in [-0.012,0,0.012] { box(skull,ink,x,-0.04,0.013,0.004,0.016,0.004,bevel:0.001) }
    }

    func punkBunny(_ body: SCNNode, _ neck: SCNNode) {
        let (latex,_,pink) = KeeperOutfit.bunny.colors
        let blush: UInt32 = 0xE38FA6, ink: UInt32 = 0x1C1820, silver: UInt32 = 0xD9DCE3
        keeperForm(body,latex,[[0.64,0.23,0.18,0],[0.72,0.25,0.19,0],[0.92,0.20,0.16,0],
                               [1.10,0.25,0.18,0],[1.24,0.27,0.18,0],[1.33,0.11,0.09,0]],roundness:0.88,detail:3,gloss:true)
        oval(body,0xF7D0D7,0,0.78,-0.20,0.09,0.09,0.09)
        oval(neck,latex,0,0.10,0,0.085,0.18,0.08,gloss:true)
        hoop(neck,ink,0.092,0.026,0,0.11,0).scale = .init(1,1.5,1)
        for i in 0..<5 {
            let a = Float(i-2)*0.55
            let spike = node(SCNCone(topRadius:0,bottomRadius:0.015,height:0.045),silver,on:neck,gloss:true)
            spike.simdPosition = [0.115*sin(a),0.11,0.115*cos(a)]
            spike.simdOrientation = simd_quatf(from:[0,1,0],to:[sin(a),0,cos(a)])
        }
        box(neck,pink,0.055,0.08,0.105,0.05,0.035,0.012,bevel:0.008).eulerAngles.y = 0.5

        let head = characterJoint(neck,0,0.44,0)
        keeperForm(head,pink,[[-0.30,0.02,0.02,0.03],[-0.27,0.13,0.12,0.03],[-0.17,0.25,0.23,0.02],[-0.03,0.32,0.29,0],
                              [0.13,0.35,0.31,-0.01],[0.27,0.32,0.29,-0.02],[0.37,0.21,0.20,-0.02],[0.42,0.02,0.02,-0.02]],detail:4,gloss:true)
        for side: Float in [-1,1] {
            let ear = characterJoint(head,side*0.12,0.30,-0.03)
            ear.eulerAngles.z = -side*0.10
            let length: Float = side < 0 ? 0.86 : 0.80
            let shell = KeeperSculpt.surface(rows:28,sides:28) { a,t in
                let w = pow(max(0.001,sin(.pi*t)),0.45)
                return [sin(a)*0.09*w,length*t,cos(a)*0.055*w-0.05*t*t]
            } color: { a,t in
                t>0.12 && t<0.92 && cos(a)>0.68 ? blush : pink
            }
            node(shell,0xFFFFFF,on:ear,gloss:true)
            characterSway(ear,by:CGFloat(side)*0.05,duration:side < 0 ? 0.86 : 1.04)
            if side > 0 {
                for y: Float in [0.16,0.24] { hoop(ear,silver,0.045,0.009,0.07,y,0.0).eulerAngles.z = .pi/2 }
            }

            // Closed, lashed eyes with mascara running down the cheeks.
            let lid = (0...10).map { i -> SIMD3<Float> in
                let t = Float(i)/10, x = side*(0.06+0.17*t)
                return [x,0.035-0.03*sin(.pi*t)-0.025*t,0.31-0.07*t*t]
            }
            oval(head,blush,side*0.15,0.035,0.27,0.11,0.05,0.05).eulerAngles.z = side*0.2
            characterLine(head,ink,lid,0.011)
            for k in 4...10 where k.isMultiple(of:2) || k == 9 {
                let p = lid[k], reach = 0.035+Float(k)*0.004
                characterLine(head,ink,[p,p+[side*reach*0.8,-reach*0.6,-0.005]],0.0055)
            }
            let drip = lid[side < 0 ? 3 : 6], fall: Float = side < 0 ? 0.20 : 0.13
            characterLine(head,ink,[drip,drip+[0,-fall*0.5,0.002],drip+[side*0.006,-fall,-0.01]],0.006)
            oval(head,ink,drip.x+side*0.006,drip.y-fall-0.012,drip.z-0.012,0.011,0.017,0.010)
            let tear = lid[side < 0 ? 7 : 3]
            characterLine(head,blush,[tear,tear+[0,-0.07,-0.005]],0.008)
            oval(head,blush,tear.x,tear.y-0.08,tear.z-0.008,0.012,0.016,0.010,gloss:true)
            oval(head,silver,side*0.325,-0.05,0.02,0.014,0.014,0.014,gloss:true)
        }
        oval(head,0xF29BB2,0,-0.095,0.305,0.032,0.024,0.02,gloss:true)
        characterLine(head,0x9A5468,(0...6).map { i in
            let x = Float(i)/3-1
            return [x*0.045,-0.17+0.012*(1-x*x),0.30]
        },0.008)
        let tape = characterJoint(head,-0.13,0.18,0.27)
        tape.eulerAngles = .init(-0.40,-0.40,0)
        for slope: Float in [-0.75,0.75] {
            box(tape,ink,0,0,0,0.055,0.20,0.016,bevel:0.008).eulerAngles.z = slope
        }
        box(tape,0xBFC2C8,0,0,0.006,0.05,0.022,0.014,bevel:0.004).eulerAngles.z = 0.75
    }
}
