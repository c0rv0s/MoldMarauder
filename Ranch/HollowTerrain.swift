import Foundation
import simd

enum HollowTerrain {
    static let radius: Float = 112
    static let segment: Float = 48
    static let finish = segment * Float(RiftJourney.finalCheckpoint)
    static let shoreStart: Float = -11
    static let shoreEnd = finish + 19
    static let returnPortal: TrailPoint = [8, -4]
    static let prison: TrailPoint = [0, finish + 6.4]
    static let approach: TrailPoint = [0, finish + 0.85]

    static func frame(_ p: TrailPoint) -> simd_quatf {
        simd_quatf(angle: p.y / radius, axis: [1, 0, 0])
            * simd_quatf(angle: -p.x / radius, axis: [0, 0, 1])
    }

    static func chart(_ p: SIMD3<Float>) -> TrailPoint {
        let n = simd_normalize(p)
        return [asin(n.x) * radius, atan2(n.z, n.y) * radius]
    }

    static func point(_ p: TrailPoint, lift: Float = 0) -> SIMD3<Float> {
        frame(p).act([0, radius + elevation(p) + lift, 0])
    }

    static func width(at distance: Float, side: Float) -> Float {
        let coast = 11.8 + 3.25 * sin(distance * 0.049 + side * 1.3)
            + 1.85 * sin(distance * 0.123 + side * 2.4) + 1.20 * sin(distance * 0.27)
        let waist = 1 - 0.58 * pow(abs(cos((distance - 4.5) * 0.064)), 4)
        let court = 1 - smooth(8, 27, abs(distance - prison.y))
        let landing = side > 0 ? 4.6 * (1 - smooth(1.2, 7, abs(distance - returnPortal.y))) : 0
        let headland = smooth(shoreStart, shoreStart + 7, distance) * (1 - smooth(shoreEnd - 7, shoreEnd, distance))
        let shelf = max(3.8, coast * waist) + court * 10 + landing
        return max(1.2, shelf * headland)
    }

    static func elevation(_ p: TrailPoint) -> Float {
        let crown = smooth(1.8, 7.5, abs(p.x))
        return 2.52 + 0.24 * sin(p.y * 0.096)
            + crown * (0.47 * sin(p.x * 0.43 + p.y * 0.19) + 0.38 * cos(p.y * 0.095 - p.x * 0.61))
    }

    static func isDry(_ p: TrailPoint) -> Bool {
        p.y > shoreStart + 1.6 && p.y < shoreEnd - 1.6
            && abs(p.x) < width(at: p.y, side: p.x < 0 ? -1 : 1) * 0.86
    }

    static func canWalk(_ p: TrailPoint) -> Bool {
        isDry(p) && simd_distance_squared(p, prison) >= 5 * 5 && simd_distance_squared(p, returnPortal) >= 0.95 * 0.95
    }

    private static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
}
