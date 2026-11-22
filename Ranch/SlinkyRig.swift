import SceneKit
import simd

final class SlinkyRig {
    struct Posture {
        let mesh: SCNGeometry
        let start: SIMD3<Float>
        let end: SIMD3<Float>
        let face: SIMD3<Float>

        init(points: [SIMD3<Float>], face: SIMD3<Float>) {
            mesh = RanchArt.moldTubeGeometry(points:points,radius:{ _ in 0.039 },tint:{ t in
                blendPigments(0xB95EBC,0x7FD9D6,pow(sin(t * .pi),1.14))
            },sides:8)
            start = points[0]
            end = points[points.count-1]
            self.face = face
        }
    }

    static let stepLength: Float = 1.71
    private static let resolution = 240
    private static let framesPerStep = 20
    private let morpher = SCNMorpher()
    private let face: SCNNode
    private let start: SCNNode
    private let end: SCNNode
    private var frame = -1

    static let rest: Posture = {
        let points = (0...resolution).map { i -> SIMD3<Float> in
            let a = Float(i) * .pi / Float(resolution)
            let center: SIMD3<Float> = [-0.95*cos(a),0.16+1.03*sin(a),0.09*cos(a)]
            let outward = simd_normalize(SIMD3<Float>(-1.03*cos(a),0.95*sin(a),0))
            return coilPoint(center, outward:outward, turn:20*a)
        }
        return Posture(points:points,face:[-0.83,0.42,0.36])
    }()

    private static let cycle: [Posture] = (0..<(framesPerStep*2)).map { index in
        let t = Float(index % framesPerStep) / Float(framesPerStep)
        let (reach,pull) = steps(at:t)
        let gap = stepLength*(reach-pull)
        let upper = 0.76 - 0.17*sin(.pi*MoldMotion.ease(t,from:0,to:0.20))
        let lead = 0.103 + upper*(1-reach) + 0.30*sin(.pi*reach)
        let heel = 0.103 + 0.76*pull + 0.26*sin(.pi*pull)
        let arch = 1.02*pow(max(0,reach-pull),0.77)
        let forward = index < framesPerStep
        let points = (0...resolution).map { i -> SIMD3<Float> in
            let u = Float(i)/Float(resolution)
            let s = forward ? u : 1-u
            let center: SIMD3<Float> = [(s-0.5)*gap,heel+(lead-heel)*s+arch*sin(.pi*s),0]
            let dy = lead-heel + arch * .pi * cos(.pi*s)
            let outward = simd_normalize(SIMD3<Float>(-dy,gap,0)) * (forward ? 1 : -1)
            return coilPoint(center,outward:outward,turn:20 * .pi * u)
        }
        return Posture(points:points,face:points[0]+[0,0.116,0.079])
    }

    private static func coilPoint(_ center: SIMD3<Float>, outward: SIMD3<Float>, turn: Float) -> SIMD3<Float> {
        let phase = turn + .pi/2
        return center+0.30*(outward*cos(phase)+[0,0,sin(phase)])
    }

    private static func steps(at t: Float) -> (reach: Float, pull: Float) {
        (MoldMotion.ease(t,from:0.105,to:0.52),MoldMotion.ease(t,from:0.53,to:0.94))
    }

    static func distance(at phase: Float) -> Float {
        let count = floor(phase)
        let (reach,pull) = steps(at:phase-count)
        return stepLength*(count+0.5*(reach+pull))
    }

    init?(node: SCNNode) {
        guard let coil = MoldJoint.spring.nodes(in:node).first,
              let face = MoldJoint.springFace.nodes(in:node).first,
              let start = MoldJoint.springStart.nodes(in:node).first,
              let end = MoldJoint.springEnd.nodes(in:node).first else { return nil }
        self.face = face
        self.start = start
        self.end = end

        // Instance weights stay separate even when the herd shares model geometry.
        morpher.calculationMode = .normalized
        morpher.targets = Self.cycle.map(\.mesh)
        coil.morpher = morpher
    }

    func pose(at phase: Float?) {
        let cycle = Self.cycle
        let index: Int, fraction: Float
        if let phase {
            let playhead = phase.truncatingRemainder(dividingBy:2)*Float(Self.framesPerStep)
            index = Int(playhead) % cycle.count
            fraction = playhead-floor(playhead)
        } else {
            guard frame >= 0 else { return }
            index = -1
            fraction = 0
        }

        if frame != index {
            if frame >= 0 {
                morpher.setWeight(0,forTargetAt:frame)
                morpher.setWeight(0,forTargetAt:(frame+1) % cycle.count)
            }
            frame = index
        }

        if index >= 0 {
            let next = (index+1) % cycle.count
            morpher.setWeight(CGFloat(1-fraction),forTargetAt:index)
            morpher.setWeight(CGFloat(fraction),forTargetAt:next)
            let a = cycle[index], b = cycle[next]
            start.simdPosition = a.start+(b.start-a.start)*fraction
            end.simdPosition = a.end+(b.end-a.end)*fraction
            face.simdPosition = a.face+(b.face-a.face)*fraction
        } else {
            start.simdPosition = Self.rest.start
            end.simdPosition = Self.rest.end
            face.simdPosition = Self.rest.face
        }
    }
}
