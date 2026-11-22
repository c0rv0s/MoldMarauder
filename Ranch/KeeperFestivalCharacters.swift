import SceneKit

extension RanchArt {
    private func spiritTail(_ root: SCNNode, base: SIMD3<Float>, lean: Float, length: Float) {
        let joint = characterJoint(root,base.x,base.y,base.z)
        let fur = KeeperSculpt.surface(rows:26,sides:28) { a,t in
            let radius = 0.20*pow(max(0.001,sin(.pi*t)),0.72)*(0.65+0.64*t)
            return [sin(a)*radius, length*t, -0.40*sin(.pi*t*0.73)+cos(a)*radius]
        } color: { _,t in
            blendPigments(0xD77945,0xFFF0CA,min(1,max(0,(t-0.64)*15)))
        }
        node(fur,0xFFFFFF,on:joint)
        joint.eulerAngles.z = lean
        characterSway(joint,by:CGFloat(lean)*0.13,duration:1.16)
    }

    func lanternKitsune(_ body: SCNNode, _ neck: SCNNode) {
        let ivory: UInt32 = 0xFFF0D2, red: UInt32 = 0xBD4A46, indigo: UInt32 = 0x414861
        keeperForm(body,indigo,[[0.64,0.38,0.29,0],[0.73,0.40,0.30,0],[1.04,0.30,0.25,0],[1.26,0.36,0.27,0],[1.35,0.18,0.16,0]],roundness:0.85)
        for side: Float in [-1,1] {
            box(body,ivory,side*0.102,1.13,0.256,0.095,0.40,0.033,bevel:0.015).eulerAngles.z = -side*0.54
            spiritTail(body,base:[side*0.15,0.73,-0.27],lean:-side*0.64,length:0.90)
        }
        spiritTail(body,base:[0,0.75,-0.32],lean:0.03,length:1.08)
        box(body,red,0,0.97,0,0.66,0.13,0.53,bevel:0.057)
        let head = characterJoint(neck,0,0.33,0)
        oval(head,0xCF764A,0,0,-0.04,0.49,0.43,0.42)
        for side: Float in [-1,1] {
            let ear = characterLeaf(head,base:[side*0.26,0.24,-0.035],length:0.49,width:0.145,bend:-0.048,tint:0xC87048,midrib:0xE59365,angle:-side*0.31)
            characterLeaf(ear,base:[0,0.065,0.041],length:0.32,width:0.083,bend:-0.024,tint:0x813C43,midrib:0xD17C70,angle:0)
        }
        let mask = keeperForm(head,ivory,[[-0.32,0.014,0.025,0.30],[-0.24,0.18,0.125,0.26],[-0.12,0.35,0.21,0.21],
                                          [0.03,0.47,0.25,0.16],[0.21,0.40,0.19,0.16],[0.32,0.21,0.10,0.14],[0.34,0.01,0.02,0.14]])
        for side: Float in [-1,1] {
            let wink = (0...10).map { i -> SIMD3<Float> in
                let t = Float(i)/10
                return [side*(0.105+0.177*t),0.023+0.055*sin(.pi*t),0.410-0.055*t]
            }
            characterLine(mask,0x563F46,wink,0.020)
            characterLine(mask,red,[[side*0.19,0.154,0.381],[side*0.26,0.17,0.344],[side*0.31,0.211,0.30]],0.025)
            characterLine(mask,red,[[side*0.24,-0.065,0.362],[side*0.30,-0.039,0.34],[side*0.352,-0.023,0.302]],0.018)
            characterLine(mask,red,[[side*0.25,-0.108,0.340],[side*0.31,-0.089,0.305]],0.014)
        }
        oval(head,0x583D46,0,-0.132,0.425,0.070,0.046,0.043)
        characterSmile(characterJoint(head,0,-0.195,0.392),width:0.072)
        let lantern = characterJoint(body,-0.37,0.79,0.20)
        hoop(lantern,0xD8A859,0.058,0.015,0,0.11,0).eulerAngles.x = .pi/2
        oval(lantern,0xFFCD65,0,0,0,0.090,0.11,0.08,glow:true)
        for h: Float in [-0.094,0.094] { oval(lantern,red,0,h,0,0.071,0.025,0.068) }
    }

    func shaman(_ body: SCNNode, _ neck: SCNNode) {
        let (cloak,_,jade) = KeeperOutfit.shaman.colors
        let bone: UInt32 = 0xEDE3CC, bark: UInt32 = 0x55403A, hollow: UInt32 = 0x121517
        keeperForm(body,cloak,[[0.55,0.40,0.33,-0.02],[0.64,0.40,0.32,-0.02],[0.86,0.32,0.26,0],
                               [1.10,0.30,0.24,0],[1.27,0.37,0.28,0],[1.35,0.15,0.14,0]],detail:3)
        for i in 0..<16 {
            let a = Float(i)*2 * .pi/16
            let tatter = characterLeaf(body,base:[0.39*sin(a),0.66,0.31*cos(a)],length:0.17+0.05*Float(i%3),width:0.07,bend:0,
                                       tint:i.isMultiple(of:2) ? cloak : 0x26302C,midrib:0x4A5A50,angle:.pi)
            tatter.eulerAngles.y = a
            tatter.eulerAngles.x = 0.22
        }
        for i in 0..<13 {
            let a = Float(i)*2 * .pi/13
            let tint: UInt32 = [0x3E5446,0x56684F,0x7B5A44][i%3]
            let plume = characterLeaf(body,base:[0.27*sin(a),1.33,0.22*cos(a)],length:0.36,width:0.10,bend:0.08,
                                      tint:tint,midrib:0xA9A27C,angle:.pi)
            plume.eulerAngles.y = a
            plume.eulerAngles.x = 0.48
        }
        box(body,bark,0,0.90,0,0.62,0.07,0.50,bevel:0.03)
        for (i,x) in [Float(-0.16),-0.08,0.08,0.16].enumerated() {
            characterLine(body,0x8C7B62,[[x,0.89,0.255],[x*1.1,0.80,0.265]],0.006)
            oval(body,i.isMultiple(of:2) ? bone : jade,x*1.1,0.785,0.265,0.018,0.026,0.018,glow:!i.isMultiple(of:2))
        }
        let beads = (0...12).map { i -> SIMD3<Float> in
            let a = Float(i)/12 * .pi
            return [0.20*cos(a),1.24-0.18*sin(a),0.235+0.05*sin(a)]
        }
        for (i,p) in beads.enumerated() where i > 0 && i < 12 {
            oval(body,i.isMultiple(of:2) ? bone : 0x9A5B45,p.x,p.y,p.z,0.026,0.026,0.024)
        }
        crystal(body,jade,0,0.99,0.27,0.17,width:1.4)
        oval(body,jade,0,1.06,0.31,0.05,0.07,0.04,glow:true).castsShadow = false

        let head = characterJoint(neck,0,0.33,0)
        oval(head,cloak,0,0.03,-0.06,0.43,0.45,0.42)
        oval(head,hollow,0,-0.02,0.04,0.34,0.38,0.31)
        let mask = characterJoint(head,0,0.02,0.06)
        mask.simdScale = [1.15,1.0,1.15]
        keeperForm(mask,bone,[[-0.36,0.03,0.03,0.30],[-0.32,0.08,0.07,0.29],[-0.20,0.11,0.10,0.25],[-0.06,0.16,0.12,0.21],
                              [0.06,0.24,0.13,0.16],[0.17,0.26,0.12,0.12],[0.25,0.21,0.10,0.09],[0.30,0.03,0.03,0.08]],detail:3)
        for side: Float in [-1,1] {
            let socket = oval(mask,hollow,side*0.115,0.075,0.255,0.075,0.052,0.045)
            socket.eulerAngles.z = side*0.32
            oval(mask,jade,side*0.11,0.07,0.29,0.026,0.020,0.016,glow:true)
            oval(mask,hollow,side*0.028,-0.25,0.385,0.016,0.030,0.02)
            characterLine(mask,jade,[[side*0.10,0.01,0.31],[side*0.115,-0.07,0.32],[side*0.10,-0.14,0.33]],0.008)
            func branch(_ points: [SIMD3<Float>], _ radii: [Float]) {
                tendril(head,bark,points:points.map { [$0.x*side,$0.y,$0.z] },radii:radii)
                let tip = points[points.count-1]
                oval(head,jade,tip.x*side,tip.y,tip.z,0.022,0.022,0.022,glow:true)
            }
            branch([[0.20,0.28,-0.02],[0.34,0.48,-0.04],[0.52,0.56,-0.10],[0.70,0.74,-0.14],[0.80,0.94,-0.06]], [0.07,0.058,0.046,0.032,0.012])
            branch([[0.33,0.47,-0.04],[0.36,0.68,0.0],[0.33,0.84,0.03]], [0.042,0.03,0.012])
            branch([[0.58,0.60,-0.11],[0.74,0.58,-0.16],[0.86,0.68,-0.18]], [0.034,0.022,0.010])
            branch([[0.68,0.71,-0.13],[0.62,0.88,-0.12],[0.56,0.98,-0.08]], [0.026,0.018,0.008])
            let charm = characterJoint(head,side*0.46,0.53,-0.07)
            characterLine(charm,0x8C7B62,[[0,0,0],[0,-0.12,0]],0.005)
            oval(charm,side < 0 ? bone : 0x9A5B45,0,-0.14,0,0.024,0.032,0.022)
            characterSway(charm,by:CGFloat(side)*0.18,duration:0.9)
        }
        characterLine(mask,jade,[[0,0.25,0.18],[0,0.15,0.275],[0,0.05,0.31]],0.010)
        characterLine(mask,0xA99A82,[[-0.05,0.22,0.22],[-0.02,0.17,0.26],[-0.04,0.13,0.28]],0.005)
    }
}
