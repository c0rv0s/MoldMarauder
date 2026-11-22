import SceneKit

enum TrailTapMark { case steps, water, blocked }

extension RanchArt {
    func fieldSign(_ title: String, color: UInt32) -> SCNNode {
        let root = SCNNode()
        let face = SCNNode()
        face.constraints = [SCNBillboardConstraint()]
        root.addChildNode(face)
        let text = SCNText(string:title,extrusionDepth:0)
        text.font = UIFont.systemFont(ofSize:22,weight:.heavy)
        text.flatness = 0.5
        let (lo,hi) = text.boundingBox, scale: Float = 0.022
        let plaque = SCNPlane(width:CGFloat((hi.x-lo.x)*scale+0.29),height:0.62)
        plaque.cornerRadius = 0.13
        node(plaque,0x392C4B,on:face,glow:true).castsShadow = false
        let ink = node(text,color,at:.init(-(lo.x+hi.x)*scale/2,-(lo.y+hi.y)*scale/2,0.018),on:face,glow:true)
        ink.simdScale = .init(repeating:scale)
        ink.castsShadow = false
        return root
    }

    func trailTapMark(_ kind: TrailTapMark, reduced: Bool) -> SCNNode {
        let root = SCNNode()
        switch kind {
        case .water:
            for radius in [0.25,0.46] { hoop(root,0xBCFFFF,radius,0.032,0,0.035,0,glow:true) }
        case .blocked:
            beam(root,0xFF927F,[-0.28,0.07,-0.28],[0.28,0.07,0.28],0.065)
            beam(root,0xFF927F,[-0.28,0.07,0.28],[0.28,0.07,-0.28],0.065)
        case .steps:
            for x: Float in [-0.14,0.14] {
                let z: Float = x < 0 ? -0.17 : 0.17
                oval(root,0xFFF2BC,x,0.035,z,0.10,0.036,0.16,glow:true)
                oval(root,0xFFF2BC,x,0.036,z-0.21,0.085,0.036,0.07,glow:true)
            }
        }
        root.enumerateChildNodes { n,_ in n.categoryBitMask = 2; n.castsShadow = false }
        if kind == .water && !reduced { root.runAction(.scale(to:2.2,duration:0.65)) }
        root.runAction(.sequence([.wait(duration:0.36),.fadeOut(duration:0.42),.removeFromParentNode()]))
        return root
    }

    func cloverBed(level: Int, size: TrailPoint) -> SCNNode {
        let bed = SCNNode(), sprig = SCNNode()
        bed.name = "clover"
        bed.position.y = 0.21
        bed.isHidden = true
        beam(sprig,0x527839,[0,0,0],[0.02,0.31,0],0.022)
        for i in 0..<3 {
            let angle = Float(i) * 2 * .pi / 3
            let leaf = oval(sprig,[0x84CA65,0xA6DA73,0x70B85F][i],0.09*sin(angle),0.24,0.09*cos(angle),0.115,0.052,0.15)
            leaf.eulerAngles.y = angle
        }
        oval(sprig,0xFFE2CE,0.02,0.35,0,0.075,0.085,0.075)
        let plant = sprig.flattenedClone()
        let width = (size.x-0.22)/Float(level)
        for row in 0..<level {
            for i in 0..<4 {
                let shoot = plant.clone()
                shoot.simdPosition = [(Float(row)+0.5-Float(level)/2)*width,0,(Float(i)-1.5)*size.y*0.20]
                shoot.eulerAngles.y = Float(row*4+i)*2.4
                bed.addChildNode(shoot)
            }
        }
        return bed
    }

    func growClover(in bed: SCNNode, progress: Float?, reduced: Bool) {
        let growth = progress ?? 0
        bed.isHidden = growth <= 0
        let scale = SIMD3<Float>(repeating:growth)
        for (index,plant) in bed.childNodes.enumerated() {
            if growth > 0 && plant.simdScale != scale { plant.simdScale = scale }
            if growth == 1 && !reduced {
                guard plant.action(forKey:"ripe") == nil else { continue }
                let hop = SCNAction.moveBy(x:0,y:0.085,z:0,duration:0.24)
                hop.timingMode = .easeOut
                let land = hop.reversed()
                land.timingMode = .easeIn
                plant.runAction(.sequence([.wait(duration:Double(index%4)*0.10),
                    .repeatForever(.sequence([hop,land,.wait(duration:1.45)]))]),forKey:"ripe")
            } else if plant.action(forKey:"ripe") != nil {
                plant.removeAction(forKey:"ripe")
                plant.position.y = 0
            }
        }
    }

    func troughFeed(size: TrailPoint) -> SCNNode {
        let pile = SCNNode()
        let width = size.x-0.29
        oval(pile,0x659545,0,0.14,0,width*0.50,0.21,0.175)
        let count = max(4,Int(width*5))
        for i in 0..<count {
            let x = width*((Float(i)+0.5)/Float(count)-0.5)
            let leaf = oval(pile,i.isMultiple(of:2) ? 0xB3D86B : 0x82C462,x,0.33,0.055*sin(Float(i)*2.4),0.11,0.052,0.081)
            leaf.eulerAngles.z = 0.35*sin(Float(i))
        }
        let feed = pile.flattenedClone()
        feed.name = "feed"
        feed.simdPosition = [0,0.215,size.y*0.30]
        feed.isHidden = true
        return feed
    }

    func setFeed(in pile: SCNNode, filled: Bool, animate: Bool) {
        guard pile.isHidden == filled else { return }
        pile.removeAction(forKey:"fill")
        pile.isHidden = !filled
        pile.simdScale = .one
        if filled && animate {
            pile.simdScale.y = 0.02
            pile.runAction(.customAction(duration:0.45) { node, time in
                node.simdScale.y = min(1,0.02 + Float(time)/0.45)
            },forKey:"fill")
        }
    }
}
