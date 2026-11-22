import SceneKit
import simd

extension RanchArt {
    func seedship() -> SCNNode {
        let ship = SCNNode()
        let shell: UInt32 = 0xFDF0CF, red: UInt32 = 0xEF7854, trim: UInt32 = 0x3F5963
        oval(ship,shell,0,1.03,0,0.84,0.94,0.76)
        oval(ship,red,0,1.72,0,0.59,0.42,0.54)
        oval(ship,0xFFCC74,0,2.04,0,0.16,0.13,0.15)
        let rim = hoop(ship,trim,0.344,0.072,0,1.16,0.69)
        rim.eulerAngles.x = .pi/2
        oval(ship,0x529FAD,0,1.16,0.70,0.32,0.32,0.113,gloss:true)
        oval(ship,0xBDEADB,-0.092,1.26,0.808,0.084,0.059,0.013)
        for x: Float in [-1,1] {
            let fin = oval(ship,red,x*0.72,0.60,-0.04,0.23,0.59,0.32)
            fin.eulerAngles.z = -x*0.36
            oval(ship,trim,x*0.90,0.145,0,0.22,0.12,0.33)
            oval(ship,0xFFE6AD,x*0.75,0.73,0.25,0.09,0.09,0.06)
        }
        oval(ship,trim,0,0.27,0,0.40,0.25,0.41)
        let body = ship.flattenedClone()
        body.name = "hull"
        let lamp = hoop(body,0xB1FFD3,0.345,0.055,0,1.16,0.765,glow:true)
        lamp.name = "readyLamp"
        lamp.eulerAngles.x = .pi/2
        lamp.isHidden = true
        let root = SCNNode()
        root.addChildNode(body)
        let flame = SCNNode()
        oval(flame,0xFF9A46,0,-0.43,0,0.29,0.62,0.30,glow:true)
        oval(flame,0xFFF1A5,0,-0.22,0.105,0.19,0.39,0.21,glow:true)
        flame.name = "exhaust"
        flame.isHidden = true
        root.addChildNode(flame)
        root.name = "ship"
        return root
    }

    func setShipReady(_ ship: SCNNode, ready: Bool, reducedMotion: Bool) {
        guard let hull = ship.childNode(withName:"hull",recursively:false) else { return }
        hull.childNode(withName:"readyLamp",recursively:false)?.isHidden = !ready
        let key = "readyHops"
        let hopping = hull.action(forKey:key) != nil
        guard hopping != (ready && !reducedMotion) else { return }
        if hopping {
            hull.removeAction(forKey:key)
            hull.position = SCNVector3Zero
            hull.eulerAngles = SCNVector3Zero
            return
        }
        func pose(height: CGFloat, tilt: CGFloat, duration: TimeInterval) -> SCNAction {
            let pose = SCNAction.group([
                .move(to:SCNVector3(0,Float(height),0),duration:duration),
                .rotateTo(x:0,y:0,z:tilt,duration:duration,usesShortestUnitArc:true)
            ])
            pose.timingMode = .easeInEaseOut
            return pose
        }
        hull.runAction(.repeatForever(.sequence([
            pose(height:0.20,tilt:-0.085,duration:0.17), pose(height:0,tilt:0,duration:0.15),
            pose(height:0.31,tilt:0.10,duration:0.19), pose(height:0,tilt:0,duration:0.20),
            .wait(duration:1.55)
        ])),forKey:key)
    }
}

enum SpaceEncounter: CaseIterable {
    case asteroidBelt, comets, nebula, visitors, solarPass

    var sky: [UInt32] {
        switch self {
        case .asteroidBelt: [0x0C1733,0x243455,0x4A3454]
        case .comets: [0x091732,0x173C59,0x365478]
        case .nebula: [0x181638,0x413665,0x704D70]
        case .visitors: [0x0C1932,0x233457,0x484068]
        case .solarPass: [0x171531,0x39304E,0x794951]
        }
    }
}

/// Draw every encounter once before reshuffling, including return flights.
struct FlightItinerary {
    private var remaining: [SpaceEncounter] = []
    private var last: SpaceEncounter?

    mutating func next() -> SpaceEncounter {
        if remaining.isEmpty {
            remaining = SpaceEncounter.allCases.shuffled()
            if remaining.last == last { remaining.swapAt(0,remaining.count-1) }
        }
        let encounter = remaining.removeLast()
        last = encounter
        return encounter
    }
}

@MainActor
final class PlanetFlight {
    static let duration: Float = 7.25
    let previous: SCNNode
    let destination: SCNNode
    let ship: SCNNode
    let departure: SIMD3<Float>
    let arrival: SIMD3<Float>
    let surfaceFrame: simd_quatf
    let sky: UIImage
    private let exhaust: SCNNode?
    private let space = SCNNode()
    private let span: SIMD3<Float>
    private let arch: Float
    private let bend: Float
    private var elapsed: Float = 0
    private var travelers: [(node: SCNNode, origin: SIMD3<Float>, time: Float, velocity: SIMD3<Float>, wake: SCNNode?)] = []

    init(previous: SCNNode, destination: SCNNode, ship: SCNNode, departure: SIMD3<Float>, arrival: SIMD3<Float>,
         surfaceFrame: simd_quatf, encounter: SpaceEncounter, art: RanchArt, seed: UInt64 = .random(in:1...UInt64.max)) {
        self.previous = previous
        self.destination = destination
        self.ship = ship
        self.departure = departure
        self.arrival = arrival
        self.surfaceFrame = surfaceFrame
        var rng = TrailRandom(state:seed)
        span = [Float.random(in:280...348,using:&rng),Float.random(in:-12...12,using:&rng),Float.random(in:-44...36,using:&rng)]
        arch = .random(in:44...57,using:&rng)
        bend = .random(in:-11...11,using:&rng)
        sky = SpaceArt.starfield(encounter.sky,rng:&rng)
        exhaust = ship.childNode(withName:"exhaust",recursively:false)
        destination.simdPosition = span
        ship.parent?.addChildNode(space)
        exhaust?.isHidden = false
        space.addChildNode(SpaceArt.dust(from:departure,to:arrival+span,height:arch,rng:&rng))
        let belt = encounter == .asteroidBelt
        let rock = (0..<3).map { SpaceArt.asteroid($0,art:art) }
        for i in 0..<(belt ? 98 : 24) {
            let progress = Float.random(in:0.10...0.91,using:&rng)
            let angle = Float.random(in:0...2 * .pi,using:&rng)
            let radius = Float.random(in:4.8...(belt ? 26 : 35),using:&rng)
            let n = rock[i%rock.count].clone()
            n.simdPosition = cruise(progress) + [0,cos(angle)*radius,sin(angle)*radius]
            let size = Float.random(in:0.32...(belt ? 2.3 : 1.25),using:&rng)
            n.simdScale = [size,size*0.78,size*1.1]
            n.eulerAngles = SCNVector3(angle,progress*9,angle*0.5)
            if i%4 == 0 { n.runAction(.repeatForever(.rotateBy(x:0.3,y:0.72,z:0.24,duration:2))) }
            space.addChildNode(n)
        }
        switch encounter {
        case .asteroidBelt:
            traveler(rock[1].clone(),x:0.47,offset:[10,2,-6],velocity:[32,-0.4,1.8],size:2.4)
            cometPass(at:0.71,offset:[21,5,-15],velocity:[-6,-1.5,7],size:0.75)
        case .comets:
            cometPass(at:0.19,offset:[15,6,-15],velocity:[35,-2,3],size:0.71)
            cometPass(at:0.33,offset:[21,1,-22],velocity:[37,-1,5],size:0.67)
            cometPass(at:0.49,offset:[13,4,-9],velocity:[38,-2,4],size:1.28)
            cometPass(at:0.66,offset:[12,8,-18],velocity:[35,-3,3],size:0.70)
            cometPass(at:0.81,offset:[18,2,-13],velocity:[37,-2,4],size:0.82)
        case .nebula:
            let clouds = SpaceArt.clouds(rng:&rng)
            for i in 0..<19 {
                let f = 0.15+0.72*Float(i)/18
                let side: Float = i.isMultiple(of:2) ? -1 : 1
                let n = clouds[i%clouds.count].clone()
                n.simdPosition = cruise(f) + [0,.random(in:-9...12,using:&rng),side * .random(in:7...19,using:&rng)]
                n.simdScale = .init(repeating:Float.random(in:0.72...1.28,using:&rng))
                space.addChildNode(n)
            }
        case .visitors:
            traveler(SpaceArt.saucer(art),x:0.52,offset:[9.5,2.1,-3.5],velocity:[72,0.7,-0.5],size:1.18)
            traveler(SpaceArt.saucer(art),x:0.64,offset:[20,5,-13],velocity:[46,0.5,-1],size:0.70)
        case .solarPass:
            let sun = SpaceArt.sun(art)
            sun.simdPosition = cruise(0.58)+[36,12,-87]
            space.addChildNode(sun)
        }
    }

    private func cruise(_ f: Float) -> SIMD3<Float> {
        let wave = sin(.pi*f)
        return departure + (arrival+span-departure)*f + [0,arch+3.8*wave,bend*sin(2 * .pi*f)*wave]
    }

    private func cometPass(at progress: Float, offset: SIMD3<Float>, velocity: SIMD3<Float>, size: Float) {
        let comet = SpaceArt.comet(heading:velocity)
        traveler(comet.node,x:progress,offset:offset,velocity:velocity,size:size,wake:comet.wake)
    }

    private func traveler(_ node: SCNNode, x: Float, offset: SIMD3<Float>, velocity: SIMD3<Float>, size: Float, wake: SCNNode? = nil) {
        node.simdScale = .init(repeating:size)
        space.addChildNode(node)
        var lo: Float = 0.075, hi: Float = 0.936
        for _ in 0..<12 {
            let mid = (lo+hi)/2
            if ease(mid,0.075,0.936)<x { lo = mid } else { hi = mid }
        }
        travelers.append((node,cruise(x)+offset,(lo+hi)*0.5*Self.duration,velocity,wake))
    }

    private func ease(_ t: Float, _ a: Float,_ b: Float) -> Float {
        let p = min(1,max(0,(t-a)/(b-a)))
        return p*p*(3-2*p)
    }

    func advance(_ dt: Float, camera: SCNNode) -> Bool {
        if elapsed == 0 && dt > 0 { RanchSound.shared.play(.rocketLaunch) }
        elapsed += dt
        let t = min(1,elapsed/Self.duration)
        let crossing = ease(t,0.075,0.936)
        let airborne = ease(t,0.012,0.274)-ease(t,0.744,0.991)
        let at = cruise(crossing) - [0,arch*(1-airborne),0]
        ship.simdPosition = at
        let bank = sin(crossing * 2 * .pi)*0.14*airborne
        ship.simdOrientation = simd_quatf(angle:-1.49*airborne,axis:[0,0,1]) * surfaceFrame * simd_quatf(angle:bank,axis:[0,1,0])
        exhaust?.scale.y = (0.72+1.5*airborne)*(1+0.12*sin(t*117))
        let chase = ease(t,0.09,0.30)-ease(t,0.77,0.96)
        let eye = SIMD3<Float>(3.7,4.4,8.2) + SIMD3<Float>(-13.8,0.2,-0.9)*chase
        camera.simdPosition = at+eye
        camera.simdLook(at:at+[3.5*chase,0.82+0.68*chase,0],up:[0,1,0],localFront:[0,0,-1])
        // Match a passing craft to the ship's clock so it stays readable during the flyby.
        for pass in travelers {
            let age = elapsed-pass.time
            pass.node.simdPosition = pass.origin+pass.velocity*age
            pass.node.isHidden = abs(age)>2.45
            if let wake = pass.wake, !pass.node.isHidden {
                let view = pass.node.simdConvertPosition(camera.simdPosition,from:nil)
                wake.eulerAngles.x = atan2(-view.y,view.z)
            }
        }
        return t >= 1
    }

    func finish() {
        space.removeFromParentNode()
        previous.removeFromParentNode()
        destination.simdPosition = .zero
        exhaust?.isHidden = true
        exhaust?.scale.y = 1
        ship.simdPosition = arrival
        ship.simdOrientation = surfaceFrame
        RanchSound.shared.play(.rocketLanding)
    }
}
