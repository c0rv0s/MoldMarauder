import SceneKit
import simd

enum SecretMoldPart: String, CaseIterable, Sendable {
    case bellEars, bell, nautilusShell, inkCaps, hourglassRings, hourglassOrb
    case kilnEmber, kilnSparks, reeds, moonCharms, prismLights, saltPipes, bobbin
}

struct SecretMoldMotion {
    private struct Track: Sendable {
        let part: SecretMoldPart
        let lane: Float
        let position: SIMD3<Float>
        let rotation: SIMD3<Float>
        let scale: SIMD3<Float>
        let opacity: CGFloat

        func apply(to node: SCNNode, at time: Float, still: Bool) {
            var p = position, r = rotation, s = scale, alpha = opacity
            if !still {
                let cycle = (time / SecretMoldMotion.period).truncatingRemainder(dividingBy:1)
                let beat = 2 * Float.pi * cycle
                let a = beat + lane*0.67
                switch part {
                case .bellEars:
                    let side: Float = position.x < 0 ? -1 : 1
                    r.z += side*(0.13*sin(2*a)+0.05*sin(5*a))
                    r.x += 0.11*sin(3*a)
                case .bell:
                    p.x += 0.105*sin(2*beat)
                    p.y += 0.043*sin(4*beat)
                    r.z += 0.21*sin(2*beat)
                    s *= 1+0.074*cos(2*beat)
                case .nautilusShell:
                    r.y += 0.30*sin(beat)
                    r.z += 0.14*sin(2*beat)
                case .inkCaps:
                    r.z += 0.15*sin(2*a)
                    r.x += 0.097*sin(2*a+0.6)
                    s.y *= 1+0.055*cos(2*a)
                case .hourglassRings:
                    let direction: Float = lane == 0 ? 1 : -1
                    r.y += direction*beat
                    r.z += 0.17*sin(2*a)
                case .hourglassOrb:
                    p.y += 0.15*sin(2*beat)
                    s *= 1+0.11*cos(2*beat)
                case .kilnEmber:
                    s *= 1+0.19*sin(2*a)+0.048*sin(5*a)
                    alpha *= CGFloat(0.87+0.13*cos(2*a))
                case .kilnSparks:
                    let t = (cycle + lane*0.073).truncatingRemainder(dividingBy:1)/0.24
                    let rise = min(1,t)
                    p += [0.23*rise*sin(lane*2.4+rise*2),0.86*rise,-0.11*rise]
                    s *= 0.68+0.45*rise
                    alpha = CGFloat(0.83*max(0,sin(.pi*rise)))
                case .saltPipes:
                    p.y += 0.075*sin(2*a)
                case .bobbin:
                    r.y += beat
                    p.y += 0.055*sin(2*a)
                case .reeds:
                    r.z += 0.17*sin(2*a)
                    r.x += 0.11*cos(2*a)
                case .moonCharms:
                    r.z += 0.27*sin(a)+0.08*sin(2*a)
                    r.x += 0.15*cos(a)
                case .prismLights:
                    let glow = pow(max(0,sin(2*a)),4)
                    s *= 0.70+0.78*glow
                    alpha = CGFloat(0.76*glow)
                }
            }
            node.simdPosition = p
            node.eulerAngles = SCNVector3(r)
            node.simdScale = s
            node.opacity = alpha
        }
    }

    private static let period: Float = 6
    private let accents: [(node: SCNNode, track: Track)]

    init?(node: SCNNode) {
        accents = SecretMoldPart.allCases.flatMap { part in
            node.childNodes(passingTest: { child, _ in child.name == part.rawValue })
                .enumerated().map { lane, child in
                    (child,Track(part:part,lane:Float(lane),position:child.simdPosition,
                                 rotation:SIMD3<Float>(child.eulerAngles),scale:child.simdScale,opacity:child.opacity))
                }
        }
        if accents.isEmpty { return nil }
    }

    func pose(at time: Float, still: Bool) {
        for (node, track) in accents { track.apply(to:node,at:time,still:still) }
    }

    func startIdle() {
        for (node, track) in accents {
            let idle = SCNAction.customAction(duration:Double(Self.period)) { child, elapsed in
                track.apply(to:child,at:Float(elapsed),still:false)
            }
            node.runAction(.repeatForever(idle))
        }
    }
}
