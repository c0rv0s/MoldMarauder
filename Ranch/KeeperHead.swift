import SceneKit

extension RanchArt {
    func keeperHead(_ body: SCNNode, look: KeeperAppearance) -> SCNNode {
        let neck = SCNNode()
        neck.position = .init(0,1.26,0.018)
        body.addChildNode(neck)
        let face = SCNNode()
        face.position.y = 0.42
        neck.addChildNode(face)
        let skin = look.skin.color, hair = look.hair.color
        let ink: UInt32 = 0x342F40
        box(face,skin,0,0,0,0.98,0.80,0.77,bevel:0.21)
        for side: Float in [-1,1] {
            oval(face,skin,side*0.472,-0.01,0,0.10,0.125,0.082)
            oval(face,ink,side*0.203,0.012,0.382,0.056,0.078,0.028)
            oval(face,0xFFF8DC,side*0.203-0.016,0.036,0.406,0.016,0.019,0.010)
            oval(face,blendPigments(skin,0xF28583,0.66),side*0.31,-0.091,0.371,0.079,0.040,0.022)
        }
        if look.outfit != nil {
            characterSmile(characterJoint(face,0,-0.153,0.388),0x9A5B54,width:0.071)
        } else {
            oval(face,0xA76356,0,-0.14,0.384,0.050,0.022,0.012)
        }
        box(face,hair,0,0.276,-0.035,1.015,0.32,0.80,bevel:0.14)
        box(face,hair,0,0.035,-0.294,0.99,0.50,0.30,bevel:0.11)
        switch look.cut {
        case .swept:
            let lock = box(face,hair,-0.12,0.19,0.343,0.64,0.24,0.15,bevel:0.08)
            lock.eulerAngles.z = 0.17
        case .curls:
            for i in 0..<4 { oval(face,hair,Float(i)*0.22-0.33,0.22,0.35,0.16,0.14,0.12) }
        case .bun:
            if look.outfit != .santa {
                oval(face,hair,0.21,0.53,-0.19,0.26,0.23,0.24)
                oval(face,0xEBA365,0.22,0.42,-0.17,0.21,0.057,0.21)
            }
        }
        if look.outfit != nil { return neck }
        let scarf: UInt32 = 0xF6B757
        box(face,scarf,0,0.310,0,1.028,0.075,0.79,bevel:0.035)
        let goggles = SCNNode()
        goggles.position = .init(0.06,0.334,0.361)
        goggles.eulerAngles.z = 0.075
        face.addChildNode(goggles)
        for side: Float in [-1,1] {
            box(goggles,0x546267,side*0.138,0,0,0.255,0.178,0.11,bevel:0.071)
            box(goggles,0xA2DAD1,side*0.138,0.006,0.052,0.176,0.112,0.041,bevel:0.046)
        }
        return neck
    }
}
