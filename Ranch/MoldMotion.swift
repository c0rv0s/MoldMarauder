import SceneKit
import simd

enum MoldJoint: String {
    case wingLeft, wingRight, spiral, shellLid, pearl, steam, lightning, echoWave
    case spring, springFace, springStart, springEnd, dustVortex, uraniumGlow

    static func wing(_ side: Float) -> Self { side < 0 ? .wingLeft : .wingRight }

    func nodes(in root: SCNNode) -> [SCNNode] {
        root.childNodes(passingTest: { node, _ in node.name == rawValue })
    }
}

enum MoldMotion {
    struct Wing {
        let joint: SCNNode
        let side: Float
        let rest: simd_quatf
        let idleFlap: Float
    }

    case wings([Wing], bird: Bool, accents: SecretMoldMotion?)
    case secret(SecretMoldMotion)
    case spring(SlinkyRig)
    case spirals([SCNNode])
    case pearl(lid: SCNNode, pearl: SCNNode)
    case steam([SCNNode])
    case lightning([SCNNode])
    case echo([SCNNode])
    case vortex(SCNNode)
    case uranium(SCNNode)

    init?(_ kind: MoldKind, node: SCNNode) {
        switch kind {
        case .slinky:
            guard let rig = SlinkyRig(node: node) else { return nil }
            self = .spring(rig)
        case .hypno:
            self = .spirals(MoldJoint.spiral.nodes(in: node))
        case .bogPearl:
            guard let lid = MoldJoint.shellLid.nodes(in: node).first,
                  let pearl = MoldJoint.pearl.nodes(in: node).first else { return nil }
            self = .pearl(lid: lid, pearl: pearl)
        case .coffee:
            self = .steam(MoldJoint.steam.nodes(in: node))
        case .storm:
            self = .lightning(MoldJoint.lightning.nodes(in: node))
        case .echo:
            self = .echo(MoldJoint.echoWave.nodes(in: node))
        case .dustDevil:
            guard let vortex = MoldJoint.dustVortex.nodes(in:node).first else { return nil }
            self = .vortex(vortex)
        case .nuclear:
            guard let glow = MoldJoint.uraniumGlow.nodes(in:node).first else { return nil }
            self = .uranium(glow)
        default:
            let accents = kind.isSecret ? SecretMoldMotion(node:node) : nil
            if kind.entry.style == .wings {
                let wings = [-1.0, 1.0].flatMap { (side: Float) in
                    MoldJoint.wing(side).nodes(in:node).map {
                        Wing(joint:$0,side:side,rest:$0.simdOrientation,idleFlap:kind == .angel ? 0.35 : 0)
                    }
                }
                guard !wings.isEmpty else { return nil }
                self = .wings(wings,bird:kind == .angel || kind == .kingfisher,accents:accents)
            } else if let accents {
                self = .secret(accents)
            } else {
                return nil
            }
        }
    }

    var secretAccents: SecretMoldMotion? {
        switch self {
        case .wings(_,_,let accents): return accents
        case .secret(let accents): return accents
        default: return nil
        }
    }

    static let flightPeriod: Float = 5.8

    static func bodyPose(kind: MoldKind, winged: Bool, time: Float, step: Float, flight: Float,
                         size: Float, darting: Bool, reduced: Bool) -> (lift: Float, squash: Float) {
        guard !reduced, kind != .slinky else { return (0, 0) }
        if winged { return (flight * (0.56 + 0.076 * sin(time * 5.1)) * size / 0.70, 0) }
        let angle = step * .pi * 2
        return (max(0, sin(angle)) * (darting ? 0.88 : 0.42 * kind.disposition.stride), cos(angle) * 0.085)
    }

    static func flight(at time: Float) -> Float {
        let t = time.truncatingRemainder(dividingBy: flightPeriod)
        return ease(t, from:1.25, to:1.93) * (1 - ease(t, from:4.33, to:5.03))
    }

    static func ease(_ t: Float, from start: Float, to end: Float) -> Float {
        let u = min(1, max(0, (t-start)/(end-start)))
        return u*u*(3-2*u)
    }

    static func poseWing(_ joint: SCNNode, side: Float, rest: simd_quatf, bird: Bool,
                         at time: Float, flight: Float, lag: Float, reduced: Bool, idleFlap: Float = 0) {
        let t = 2 * Float.pi * time * (bird ? 9 : 14) / flightPeriod
        let flap = reduced ? 0 : max(flight,idleFlap)*sin(t-lag)
        let fold = reduced ? 0 : 1-flight
        let swing = simd_quatf(angle:side*(0.27*fold+flap*(bird ? 0.12 : 0.56)),axis:[0,1,0])
        let raise = simd_quatf(angle:side*flap*(bird ? 0.64 : 0.21),axis:[0,0,1])
        joint.simdOrientation = raise*swing*rest
    }

    func pose(at time: Float, step: Float, flight: Float, resting: Bool, reduced: Bool) {
        switch self {
        case .wings(let wings, let bird, let accents):
            accents?.pose(at:time,still:reduced || resting)
            for (index, wing) in wings.enumerated() {
                Self.poseWing(wing.joint,side:wing.side,rest:wing.rest,bird:bird,
                              at:time,flight:flight,lag:Float(index%2)*0.34,reduced:reduced,
                              idleFlap:resting ? 0 : wing.idleFlap)
            }
        case .secret(let accents):
            accents.pose(at:time,still:reduced || resting)
        case .spring(let rig):
            rig.pose(at: reduced || resting ? nil : step)
        case .spirals(let eyes):
            for (i, eye) in eyes.enumerated() {
                eye.eulerAngles.z = reduced ? 0 : time*(i == 0 ? 2.27 : -2.04)
            }
        case .pearl(let lid, let pearl):
            let t = time.truncatingRemainder(dividingBy: 5.6)
            let open = reduced || resting ? 1 : 1-Self.ease(t,from:1.64,to:2.46)+Self.ease(t,from:3.23,to:4.11)
            lid.eulerAngles.x = -1.19*open
            pearl.simdPosition = [0,0.37+0.28*open,0.10+0.048*open]
            pearl.simdScale = .init(repeating:0.57+0.43*open)
        case .steam(let wisps):
            for (i, wisp) in wisps.enumerated() {
                let t = (time/1.95+Float(i)*0.47).truncatingRemainder(dividingBy: 1)
                wisp.isHidden = reduced || resting
                guard !wisp.isHidden else { continue }
                let offset = Float(i)*0.19-0.105
                wisp.simdPosition = [offset+0.18*sin(t*4.6+Float(i))*t,1.17+0.77*t,0.05-Float(i)*0.08]
                wisp.simdScale = .init(repeating:0.51+0.57*t)
                wisp.opacity = CGFloat(0.68*pow(sin(.pi*t), 0.94))
            }
        case .lightning(let bolts):
            for (i, bolt) in bolts.enumerated() {
                let t = (time+0.70).truncatingRemainder(dividingBy: 4.8) - Float(i)*0.25
                bolt.isHidden = reduced || resting || t < 0 || t >= 0.42
                guard !bolt.isHidden else { continue }
                let progress = t/0.42, side: Float = i == 0 ? 1 : -1
                bolt.simdPosition = [side*(0.51+0.50*progress),0.60-0.69*progress,0.61+0.29*progress]
                bolt.simdScale = .init(repeating:0.68+progress*0.40)
                bolt.eulerAngles.z = side*0.54
                bolt.opacity = CGFloat(Self.ease(progress,from:0,to:0.14)*(1-Self.ease(progress,from:0.44,to:1)))
            }
        case .vortex(let vortex):
            vortex.eulerAngles.y = reduced || resting ? 0 : time * 4.5
            vortex.eulerAngles.z = reduced || resting ? 0 : 0.08*sin(time*2.2)
        case .uranium(let glow):
            let pulse: Float = reduced || resting ? 0 : sin(time*2.7)
            glow.opacity = CGFloat(0.48+pulse*0.13)
            glow.simdScale = .init(repeating:1+pulse*0.09)
        case .echo(let waves):
            for (i, wave) in waves.enumerated() {
                let t = (time*0.69+1-Float(i)/3).truncatingRemainder(dividingBy: 1)
                let radius = 0.55 + Float(i)*0.22
                let scale = reduced || resting ? 1 : (0.41+0.82*t)/radius
                wave.simdScale = [scale,scale,1]
                wave.opacity = reduced || resting ? 1 : CGFloat(Self.ease(t,from:0,to:0.13)*(1-Self.ease(t,from:0.34,to:1)))
            }
        }
    }
}
