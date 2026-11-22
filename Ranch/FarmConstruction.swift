import SceneKit

extension RanchArt {
    func retireFence(_ old: SCNNode, into replacement: SCNNode, from oldLevel: Int, to newLevel: Int) {
        old.removeFromParentNode()
        replacement.addChildNode(old)
        let ratio = TrailMap.pastureSize(newLevel) / TrailMap.pastureSize(oldLevel)
        let spread = SCNAction.customAction(duration: 0.86) { fence, elapsed in
            let t = min(1, Float(elapsed) / 0.86)
            let size = 1 + (ratio - 1) * (t * t * (3 - 2 * t))
            fence.simdScale = [size.x, 1, size.y]
            fence.opacity = CGFloat(min(1, (1 - t) * 2))
        }
        old.runAction(.sequence([spread, .removeFromParentNode()]))
    }

    /// Animate local pieces so the planet frame and the mill's rotor keep their own transforms.
    func construct(_ model: SCNNode, replacing old: SCNNode, habitat: Habitat, size: TrailPoint) {
        guard let house = model.childNode(withName:"house", recursively:false),
              let footing = model.childNode(withName:"foundation", recursively:false) else {
            old.removeFromParentNode()
            return
        }
        let relative = model.simdConvertTransform(old.simdTransform, from:old.parent)
        let work = SCNNode()
        model.addChildNode(work)
        old.removeFromParentNode()
        old.name = nil
        old.simdTransform = relative
        work.addChildNode(old)
        let retire = SCNAction.group([.fadeOut(duration:0.38), .scale(by:0.82,duration:0.40)])
        old.runAction(.sequence([.wait(duration:0.47),retire,.removeFromParentNode()]))

        func assemble(_ part: SCNNode, delay: Double, duration: Double, start: SIMD3<Float>, lift: Float, bounce: Float) {
            let base = part.simdPosition, scale = part.simdScale
            part.simdScale = scale*start
            part.simdPosition.y = base.y+lift
            part.opacity = 0
            let grow = SCNAction.customAction(duration:duration) { node, elapsed in
                let t = min(1,Float(elapsed)/Float(duration))
                let ease = t*t*(3-2*t)
                let settle = bounce*sin(t * .pi*2)*sin(t * .pi)
                node.simdScale = scale*(start+(SIMD3<Float>(repeating:1)-start)*ease)
                node.simdPosition = base+[0,lift*(1-ease)+settle,0]
                node.opacity = CGFloat(min(1,t*4))
            }
            part.runAction(.sequence([.wait(duration:delay), grow, .run { node in
                node.simdPosition = base
                node.simdScale = scale
                node.opacity = 1
            }]))
        }

        assemble(footing,delay:0.36,duration:0.72,start:[0.65,0.55,0.65],lift:0,bounce:0)
        for part in house.childNodes {
            if part.name == "walls" {
                assemble(part,delay:0.66,duration:0.92,start:[0.89,0.12,0.89],lift:0,bounce:0)
            } else {
                let height = max(0,part.position.y)
                assemble(part,delay:1.05+Double(min(0.42,height*0.08)),duration:0.65,
                         start:[0.78,0.64,0.78],lift:0.70,bounce:0.075)
            }
        }
        let palette = habitat.farmPalette
        for i in 0..<14 {
            let a = Float(i)*2 * .pi/14
            let x = cos(a)*size.x*0.48, z = sin(a)*size.y*0.48
            let spark = farmDrum(work,i.isMultiple(of:3) ? palette.trim : palette.lamp,
                                 at:[x,0.13,z],base:0.055,top:0.015,height:0.13,sides:4,lit:true)
            spark.opacity = 0
            spark.runAction(.sequence([.wait(duration:0.48+Double(i%5)*0.10),
                .fadeIn(duration:0.14),.group([.moveBy(x:CGFloat(x*0.12),y:CGFloat(0.62+0.48*sin(a)*sin(a)),z:CGFloat(z*0.12),duration:0.74),
                                              .fadeOut(duration:0.74)])]))
        }
        model.runAction(.sequence([.wait(duration:2.25),.run { _ in work.removeFromParentNode() }]),forKey:"construction")
    }
}
