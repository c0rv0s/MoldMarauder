import Foundation

struct KeeperStep {
    var forward: Float
    var lift: Float
    var roll: Float

    // Rotate the shoe around its heel or toe while that edge is bearing weight.
    var ankleHeight: Float {
        let end: Float = roll > 0 ? 0.255 : -0.119
        return lift + 0.113 * cos(roll) + end * sin(roll)
    }

    var ankleForward: Float {
        let end: Float = roll > 0 ? 0.255 : -0.119
        return forward + 0.113 * sin(roll) + end * (1-cos(roll))
    }
}

struct KeeperGait {
    static let modelScale: Float = 0.93
    static let thigh: Float = 0.26
    static let shin: Float = 0.29
    static let restHeight: Float = 0.635
    static let halfStance: Float = 0.153
    static let jogSpeed: Float = 5.7
    static let runSpeed: Float = 6.9

    private(set) var phase: Float = 0.25
    private(set) var weight: Float = 0
    private(set) var jog: Float = 0
    private var stride: Float = 0
    private var stance: Float { 0.59 - jog * 0.235 }
    private var angle: Float { phase * 2 * .pi }
    var swing: Float { cos(angle) * weight }
    var support: Float { sin(angle-0.18) * weight }
    var loading: Float { cos(2 * angle - 0.94) * weight }
    var hipHeight: Float { Self.restHeight - (0.028 + 0.037*jog)*weight - (0.026 + 0.021*jog)*loading }
    var lean: Float { (0.115 + 0.17*jog)*weight + (0.021+0.010*jog)*loading }

    mutating func advance(distance: Float, dt: Float) {
        guard dt > 0 else { return }
        let speed = distance / dt
        let response = 1 - exp(-dt * 16)
        weight += (min(1,speed/0.95) - weight)*response
        let run = min(1,max(0,(speed-2.3)/1.85))
        jog += (run*run*(3-2*run)-jog)*response
        let cyclesPerSecond = min(speed/0.95,0.80 + 0.24*min(speed,2.6) + 0.92*jog)
        let targetStride = cyclesPerSecond > 0 ? speed/(cyclesPerSecond*Self.modelScale) : 0
        stride += (targetStride-stride)*response
        if distance > 0.0001 {
            phase = (phase + cyclesPerSecond*dt).truncatingRemainder(dividingBy:1)
        } else if weight < 0.003 {
            weight = 0
            stride = 0
            phase = 0.25
        }
    }

    func foot(_ index: Int) -> KeeperStep {
        let p = (phase + Float(index)*0.5).truncatingRemainder(dividingBy:1)
        let travel = stride*stance
        let front = travel*(0.46-0.045*jog)
        let heel = -0.15+0.075*jog, toe = 0.40+0.18*jog
        if p < stance {
            let t = p/stance
            let roll = heel*(1-smooth(t/0.21)) + toe*smooth((t-0.54)/0.46)
            return .init(forward:front-travel*t,lift:0,roll:roll*weight)
        }
        let t = (p-stance)/(1-stance)
        // Match ground speed at release and contact; recover the heel before swinging forward.
        let edge = 1-2*t
        let carry = stride*(1-stance)*t*(1-t)*edge*edge*edge
        let forward = front - travel*(1-smooth(t)) - carry
        let clearance = sin(.pi * pow(t,0.82))
        let roll = toe*(1-smooth((t-0.10)/0.61)) + heel*smooth((t-0.47)/0.43)
        return .init(forward:forward,lift:(0.118+0.125*jog)*clearance*clearance*weight,roll:roll*weight)
    }

    private func smooth(_ value: Float) -> Float {
        let t = min(1,max(0,value))
        return t*t*(3-2*t)
    }
}
