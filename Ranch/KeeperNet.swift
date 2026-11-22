import SceneKit
import UIKit

struct KeeperNet {
    let grip = SCNNode()
    let shaft: SCNNode
    let basket = SCNNode()

    init(art: RanchArt) {
        let pole = SCNNode()
        art.beam(pole,0xD39B62,[0,0,0],[0,0,1],0.034)
        shaft = pole.flattenedClone()
        grip.addChildNode(shaft)
        art.beam(grip,0x775064,[0,0,-0.105],[0,0,0.15],0.045)
        grip.addChildNode(basket)
        art.hoop(basket,0x9DEBCD,0.69,0.036,0,0,0)
        art.hoop(basket,0xE7BD81,0.685,0.014,0,0.032,0)
        let bag = KeeperSculpt.surface(rows:16,sides:40,point:{ angle,t in
            let radius = 0.683*pow(max(0.001,1-t*t),0.62)
            return [sin(angle)*radius,t*0.79,cos(angle)*radius+0.066*t*t]
        })
        bag.firstMaterial = Self.mesh
        basket.addChildNode(SCNNode(geometry:bag))
        grip.isHidden = true
    }

    // Aim from the hand to the ferrule at the near edge of the hoop.
    func place(rim: SIMD3<Float>, tilt: Float, bank: Float, on keeper: SCNNode) {
        let rotation = simd_quatf(angle:bank,axis:[0,0,1]) * simd_quatf(angle:tilt,axis:[1,0,0])
        let socket = rim + rotation.act([0,0,-0.68])
        let hand = keeper.simdConvertPosition(.zero,from:grip)
        let delta = socket-hand
        let length = max(0.001,simd_length(delta))
        grip.simdWorldOrientation = keeper.simdWorldOrientation * simd_quatf(from:[0,0,1],to:delta/length)
        shaft.simdScale = [1,1,length]
        basket.simdWorldOrientation = keeper.simdWorldOrientation * rotation
        basket.simdPosition = grip.simdConvertPosition(rim,from:keeper)
    }

    private static let mesh: SCNMaterial = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let tile = UIGraphicsImageRenderer(size:.init(width:64,height:64),format:format).image { ctx in
            let g = ctx.cgContext
            g.setFillColor(pigment(0xB4E8DB,alpha:0.13).cgColor)
            g.fill(.init(x:0,y:0,width:64,height:64))
            g.setStrokeColor(pigment(0xE6FFF0,alpha:0.89).cgColor)
            g.setLineWidth(3.2)
            for x in [-32,32,96] {
                g.move(to:.init(x:x,y:0)); g.addLine(to:.init(x:x-32,y:32))
                g.addLine(to:.init(x:x,y:64)); g.addLine(to:.init(x:x+32,y:32))
                g.closePath()
            }
            g.strokePath()
        }
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = tile
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(12,3,1)
        m.diffuse.mipFilter = .linear
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        return m
    }()
}
