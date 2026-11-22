import SceneKit
import UIKit
import simd

struct KeeperLeg {
    let hip: SCNNode
    let knee: SCNNode
    let ankle: SCNNode

    func place(ankleTarget: SIMD3<Float>, roll: Float, pelvis: SCNNode) {
        let joint = pelvis.simdPosition + pelvis.simdOrientation.act(hip.simdPosition)
        let offset = ankleTarget - joint
        let down = hypot(offset.x,offset.y)
        let upper = KeeperGait.thigh, lower = KeeperGait.shin
        let reach = min(upper+lower-0.0001,max(abs(upper-lower)+0.0001,hypot(offset.z,down)))
        let hipBend = acos(min(1,max(-1,(upper*upper+reach*reach-lower*lower)/(2*upper*reach))))
        let kneeBend = acos(min(1,max(-1,(reach*reach-upper*upper-lower*lower)/(2*upper*lower))))
        let pitch = -atan2(offset.z,down)-hipBend
        let lateral = simd_quatf(angle:atan2(offset.x,-offset.y),axis:[0,0,1])
        hip.simdOrientation = pelvis.simdOrientation.inverse * lateral * simd_quatf(angle:pitch,axis:[1,0,0])
        knee.eulerAngles.x = kneeBend
        let shin = lateral * simd_quatf(angle:pitch+kneeBend,axis:[1,0,0])
        ankle.simdOrientation = shin.inverse * simd_quatf(angle:roll,axis:[1,0,0])
    }
}

struct KeeperModel {
    let root: SCNNode
    let flies: Bool
    let pelvis: SCNNode
    let body: SCNNode
    let neck: SCNNode
    let legs: [KeeperLeg]
    let arms: [SCNNode]
    let elbows: [SCNNode]
    let backpackFlap: SCNNode
    let net: KeeperNet
    let zapper: SCNNode
    let muzzle: SCNNode

    func pose(_ gait: KeeperGait, feet: [KeeperStep], reducedMotion: Bool) {
        let sway: Float = reducedMotion ? 0.45 : 1
        if flies {
            pelvis.simdPosition = [0, KeeperGait.restHeight, 0.019]
            pelvis.eulerAngles = .init(0.12*gait.weight, 0, -0.09*gait.swing*sway)
            body.eulerAngles = .init(0.14*gait.weight, 0, 0)
            neck.eulerAngles = .init(-0.12*gait.weight, 0, 0)
            for (i, side) in [Float(-1),1].enumerated() {
                arms[i].eulerAngles = .init(-0.34,0,side*0.46)
                elbows[i].eulerAngles = .init(-0.56,0,0)
                legs[i].hip.eulerAngles = .init(0.50,0,side*0.45)
                legs[i].knee.eulerAngles = .init(0.72,0,0)
            }
            return
        }
        let shift = -gait.support * (0.055-0.022*gait.jog) * sway
        pelvis.simdPosition = [shift,gait.hipHeight,0.019]
        pelvis.eulerAngles = .init(0,gait.swing*(0.11+0.045*gait.jog),gait.support*0.065*sway)
        let targets: [SIMD3<Float>] = feet.enumerated().map { index, step in
            let x: Float = index == 0 ? -KeeperGait.halfStance : KeeperGait.halfStance
            return [x,step.ankleHeight,0.019 + step.ankleForward]
        }
        for (leg,target) in zip(legs,targets) {
            let hip = pelvis.simdOrientation.act(leg.hip.simdPosition)
            let delta = target-(pelvis.simdPosition+hip)
            let reach = KeeperGait.thigh + KeeperGait.shin - 0.009
            let down = sqrt(max(0,reach*reach-delta.x*delta.x-delta.z*delta.z))
            pelvis.position.y = min(pelvis.position.y,target.y+down-hip.y)
        }
        for i in legs.indices {
            legs[i].place(ankleTarget:targets[i],roll:feet[i].roll,pelvis:pelvis)
        }
        body.eulerAngles = .init(gait.lean,-gait.swing*(0.23+0.10*gait.jog),-gait.support*0.092*sway)
        neck.eulerAngles = .init(-0.62*gait.lean,-0.57*(pelvis.eulerAngles.y+body.eulerAngles.y),
                                 -0.62*(pelvis.eulerAngles.z+body.eulerAngles.z))
        for (i,side) in [Float(-1),1].enumerated() {
            let beat = -side*gait.swing
            arms[i].eulerAngles.x = -0.10 + beat*(0.40+0.30*gait.jog)
            arms[i].eulerAngles.z = side*(0.16+0.025*beat)
            elbows[i].eulerAngles.x = -0.18-(0.15+0.61*gait.jog)*gait.weight+0.14*beat
        }
    }

}

extension RanchArt {
    func keeper(_ look: KeeperAppearance) -> KeeperModel {
        let root = SCNNode(), pelvis = SCNNode(), body = SCNNode()
        let rest = SIMD3<Float>(0,KeeperGait.restHeight,0.019)
        pelvis.simdPosition = rest
        let character = look.outfit.flatMap { $0.isCharacter ? $0 : nil }
        if character == .bee {
            let flight = SCNNode()
            flight.name = "beeFlight"
            flight.position.y = 0.38
            root.addChildNode(flight)
            flight.addChildNode(pelvis)
            keeperBreathe(flight, rise: 0.085, duration: 0.55)
        } else {
            root.addChildNode(pelvis)
        }
        let waist = SIMD3<Float>(0,0.847,0.012)
        body.pivot = SCNMatrix4MakeTranslation(waist.x,waist.y,waist.z)
        body.simdPosition = waist-rest-[0,0.177,0]
        pelvis.addChildNode(body)
        let palette = look.outfit?.colors
        let cloth = palette?.cloth ?? look.jacket.color
        let rib = blendPigments(cloth,0x20333C,0.48)
        let vanilla: UInt32 = palette?.accent ?? 0xF4DFC1, canvas: UInt32 = palette?.trim ?? 0x353345

        let neck: SCNNode, flap: SCNNode
        if let character {
            neck = SCNNode()
            neck.position = .init(0,1.26,0.018)
            body.addChildNode(neck)
            flap = SCNNode()
            body.addChildNode(flap)
            keeperCharacter(character, body: body, neck: neck)
        } else {
            (neck, flap) = fieldClothes(look, pelvis: pelvis, body: body)
        }

        var legs: [KeeperLeg] = [], arms: [SCNNode] = [], elbows: [SCNNode] = []
        let net = KeeperNet(art:self), zapper = SCNNode(), muzzle = SCNNode()
        for side: Float in [-1,1] {
            let hip = SCNNode(), knee = SCNNode(), ankle = SCNNode()
            hip.position = .init(side * KeeperGait.halfStance,0,0)
            knee.position.y = -KeeperGait.thigh
            ankle.position.y = -KeeperGait.shin
            pelvis.addChildNode(hip)
            hip.addChildNode(knee)
            knee.addChildNode(ankle)
            if let character {
                characterLeg(character, hip: hip, knee: knee, ankle: ankle)
            } else {
                box(hip,canvas,0,-0.11,0,0.24,0.29,0.27,bevel:0.08)
                box(knee,rib,0,-0.11,0,0.21,0.28,0.22,bevel:0.07)
                box(ankle,palette?.trim ?? 0x584854,0,-0.015,0.065,0.30,0.22,0.40,bevel:0.08)
                box(ankle,vanilla,0,-0.083,0.065,0.31,0.074,0.415,bevel:0.034)
            }
            let leg = KeeperLeg(hip:hip,knee:knee,ankle:ankle)
            leg.place(ankleTarget:[hip.position.x,0.113,rest.z],roll:0,pelvis:pelvis)
            legs.append(leg)

            let arm = SCNNode(), elbow = SCNNode()
            arm.position = .init(side*0.263,1.239,0.013)
            arm.eulerAngles = .init(-0.095,0,side*0.21)
            elbow.position = .init(side*0.036,-0.258,0.018)
            elbow.eulerAngles.x = -0.16
            body.addChildNode(arm)
            arm.addChildNode(elbow)
            if let character {
                arm.position.x = side * (character == .bokChoy ? 0.41 : character == .cat || character == .bunny ? 0.30 : 0.34)
                characterArm(character, arm: arm, elbow: elbow, side: side)
            } else {
                box(arm,cloth,side*0.045,-0.12,0,0.25,0.34,0.30,bevel:0.09)
                box(elbow,look.skin.color,side*0.045,-0.14,0.014,0.20,0.25,0.23,bevel:0.085)
                if look.outfit == .santa {
                    oval(arm,vanilla,side*0.047,-0.23,0,0.144,0.063,0.155)
                } else if look.outfit == .raver {
                    for i in 0..<3 {
                        let ring = hoop(elbow,[0xFF6FB0,0x66F3DB,0xFFC576][i],0.104,0.018,side*0.04,-0.102-Float(i)*0.048,0.014,glow:true)
                        ring.scale.z = 1.09
                    }
                }
            }
            arms.append(arm)
            elbows.append(elbow)

            if side == 1 {
                net.grip.position = .init(0.015,-0.208,0.043)
                zapper.position = net.grip.position
                elbow.addChildNode(net.grip)
                elbow.addChildNode(zapper)
                buildZapper(zapper,muzzle:muzzle)
                zapper.isHidden = true
            }
        }
        return KeeperModel(root:root,flies:character == .bee,pelvis:pelvis,body:body,neck:neck,legs:legs,arms:arms,elbows:elbows,backpackFlap:flap,net:net,zapper:zapper,muzzle:muzzle)
    }

    private func fieldClothes(_ look: KeeperAppearance, pelvis: SCNNode, body: SCNNode) -> (SCNNode, SCNNode) {
        let palette = look.outfit?.colors
        let cloth = palette?.cloth ?? look.jacket.color
        let rib = blendPigments(cloth,0x20333C,0.48)
        let vanilla: UInt32 = palette?.accent ?? 0xF4DFC1, canvas: UInt32 = palette?.trim ?? 0x353345
        let peach: UInt32 = palette?.accent ?? 0xF28B66, brass: UInt32 = palette?.accent ?? 0xE5BE73

        box(pelvis,canvas,0,-0.002,0,0.55,0.27,0.39,bevel:0.10)
        box(body,cloth,0,1.027,0,0.72,0.58,0.48,bevel:0.14)
        box(body,rib,0,0.808,0.01,0.67,0.094,0.46,bevel:0.045)
        box(body,palette?.trim ?? 0xFFBA66,0,1.265,0,0.64,0.15,0.49,bevel:0.07)
        box(body,peach,-0.18,1.14,0.242,0.13,0.22,0.042,bevel:0.02).eulerAngles.z = -0.20
        box(body,vanilla,0.16,1.12,0.247,0.12,0.10,0.032,bevel:0.02)
        let neck = keeperHead(body,look:look)
        box(body,palette?.trim ?? 0xCA7354,0,1.04,-0.28,0.51,0.49,0.26,bevel:0.09)
        box(body,brass,0,1.16,-0.42,0.45,0.12,0.08,bevel:0.04)
        oval(body,0x664451,0,1.28,-0.32,0.215,0.018,0.117)
        let flap = SCNNode()
        flap.position = .init(0,1.29,-0.216)
        body.addChildNode(flap)
        box(flap,palette?.trim ?? 0xCB8758,0,0,-0.115,0.52,0.065,0.27,bevel:0.032)

        if let outfit = look.outfit { keeperCostume(outfit, body: body, neck: neck) }
        return (neck, flap)
    }

    private func buildZapper(_ root: SCNNode, muzzle: SCNNode) {
        let casing: UInt32 = 0x665981
        let enamel: UInt32 = 0xE5AE76
        let beamTint: UInt32 = 0x9FF6E4
        let grip = box(root,casing,0,-0.080,-0.037,0.115,0.230,0.155,bevel:0.034)
        grip.eulerAngles.x = -0.18
        box(root,casing,0,0.052,0.141,0.218,0.190,0.469,bevel:0.062)
        box(root,enamel,0,0.106,0.130,0.239,0.111,0.350,bevel:0.039)
        node(SCNCylinder(radius:0.086,height:0.23),0x8F82AB,at:.init(0,0.065,0.373),on:root)
            .eulerAngles.x = .pi/2
        let rim = hoop(root,beamTint,0.061,0.021,0,0.065,0.494,glow:true)
        rim.eulerAngles.x = .pi/2
        oval(root,0x463E65,0,0.065,0.490,0.053,0.053,0.021)
        for side: Float in [-1,1] {
            let cell = oval(root,beamTint,0.115*side,0.061,0.149,0.019,0.042,0.089,gloss:true,glow:true)
            cell.eulerAngles.x = 0.115
        }
        muzzle.position = .init(0,0.065,0.516)
        root.addChildNode(muzzle)
    }

    func burrow(tint: UInt32) -> SCNNode {
        let mound = SCNNode()
        oval(mound, tint, 0,0.07,0,0.53,0.21,0.43)
        oval(mound, 0x523A54, 0,0.135,0.13,0.249,0.077,0.19)
        for i in 0..<5 {
            let a = Float(i)*1.25664
            let x = cos(a)*0.51, z = sin(a)*0.41
            oval(mound,0xBE997F,x,0.10,z,0.106,0.068,0.089)
        }
        return mound.flattenedClone()
    }
}

struct SentryModel {
    let root = SCNNode()
    let swivel = SCNNode()
    let barrel = SCNNode()
    let muzzle = SCNNode()

    init(art: RanchArt, level: Int) {
        let iron: UInt32 = 0x484459, brass: UInt32 = 0xE7A155, enamel: UInt32 = 0x397F80
        let lens: UInt32 = 0xA7FFF1
        let stand = SCNNode()
        for i in 0..<3 {
            let angle = Float(i) * 2 * .pi / 3
            let toe = SIMD3<Float>(sin(angle)*0.57,0.10,cos(angle)*0.57)
            art.beam(stand,iron,toe,[toe.x*0.36,0.57,toe.z*0.36],0.11)
            let foot = art.box(stand,brass,toe.x,0.075,toe.z,0.27,0.14,0.36,bevel:0.055)
            foot.eulerAngles.y = angle
        }
        art.node(SCNCylinder(radius:0.37,height:0.23),iron,at:.init(0,0.54,0),on:stand)
        art.hoop(stand,brass,0.32,0.044,0,0.65,0)
        root.addChildNode(stand.flattenedClone())

        let yoke = SCNNode()
        art.box(yoke,enamel,0,0.05,0,0.82,0.22,0.52)
        for side: Float in [-1,1] {
            art.box(yoke,enamel,side*0.38,0.24,0,0.14,0.50,0.45)
            art.oval(yoke,brass,side*0.453,0.36,0,0.052,0.13,0.13)
        }
        swivel.addChildNode(yoke.flattenedClone())
        swivel.position.y = 0.68
        root.addChildNode(swivel)

        let gun = SCNNode()
        art.box(gun,iron,0,0,0,0.62,0.48,0.81,bevel:0.12)
        art.box(gun,brass,0,0.17,-0.04,0.65,0.20,0.69)
        art.box(gun,enamel,0,0,0.50,0.37,0.34,0.66,bevel:0.07)
        for z: Float in [0.48,0.68,0.87] {
            let collar = SCNCylinder(radius:z > 0.8 ? 0.25 : 0.22,height:0.095)
            collar.radialSegmentCount = 12
            art.node(collar,iron,at:.init(0,0,z),on:gun).eulerAngles.x = .pi/2
        }
        art.hoop(gun,lens,0.157,0.032,0,0,0.927,glow:true).eulerAngles.x = .pi/2
        art.oval(gun,lens,0,0,0.935,0.106,0.106,0.043,glow:true)
        for i in 0..<level {
            art.oval(gun,lens,0,0.274,Float(i)*0.13-0.21,0.087,0.026,0.042,glow:true)
        }
        barrel.addChildNode(gun.flattenedClone())
        barrel.position.y = 0.36
        swivel.addChildNode(barrel)
        muzzle.position.z = 0.985
        barrel.addChildNode(muzzle)
        let size = 1 + Float(level-1)*0.13
        root.simdScale = [size,size,size]
    }

    func track(_ target: SCNVector3, dt: Float) -> Bool {
        let aim = root.simdConvertPosition(SIMD3<Float>(target),from:nil) - [0,swivel.position.y+barrel.position.y,0]
        let yaw = atan2(aim.x,aim.z), pitch = -atan2(aim.y,hypot(aim.x,aim.z))
        func turn(_ current: Float, toward goal: Float) -> Float {
            let delta = atan2(sin(goal-current),cos(goal-current))
            return current + max(-dt*7,min(dt*7,delta))
        }
        swivel.eulerAngles.y = turn(swivel.eulerAngles.y,toward:yaw)
        barrel.eulerAngles.x = turn(barrel.eulerAngles.x,toward:pitch)
        return cos(yaw-swivel.eulerAngles.y)>0.998 && abs(pitch-barrel.eulerAngles.x)<0.06
    }
}
