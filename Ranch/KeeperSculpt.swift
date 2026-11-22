import SceneKit
import simd

// Angle zero faces the camera. Rows run from the lower rim to the upper rim.
enum KeeperSculpt {
    static func surface(rows: Int, sides: Int, point: (Float, Float) -> SIMD3<Float>,
                        color: ((Float, Float) -> UInt32)? = nil,
                        uv: ((SIMD3<Float>, Float) -> CGPoint)? = nil) -> SCNGeometry {
        var mesh = ScenicMesh()
        for row in 0...rows {
            let t = Float(row) / Float(rows)
            for column in 0...sides {
                let u = Float(column) / Float(sides)
                let a = (u - 0.5) * 2 * .pi
                let p = point(a, t)
                let across = point(a + 0.003, t) - point(a - 0.003, t)
                let up = point(a, min(1, t + 0.001)) - point(a, max(0, t - 0.001))
                let n = simd_cross(across, up)
                let normal: SIMD3<Float> = simd_length_squared(n) > 1e-16 ? simd_normalize(n) : [0, 1, 0]
                let tex = uv?(p, a) ?? CGPoint(x: CGFloat(u), y: CGFloat(t))
                mesh.vertex(p, normal: normal, u: Float(tex.x), v: Float(tex.y), color: (color?(a,t)).map(linearPigment))
                if row < rows && column < sides {
                    let i = UInt32(row * (sides + 1) + column)
                    let stride = UInt32(sides + 1)
                    mesh.quad(i, i + 1, i + stride, i + stride + 1)
                }
            }
        }
        return mesh.geometry()
    }

    // SceneKit interprets vertex colors in linear light, while the palette uses sRGB.
    private static let linearChannel: [UInt32] = (0...255).map { i in
        let v = Float(i) / 255
        let linear = v <= 0.04045 ? v/12.92 : pow((v+0.055)/1.055,2.4)
        return UInt32((linear*255).rounded())
    }

    private static func linearPigment(_ color: UInt32) -> UInt32 {
        linearChannel[Int((color >> 16) & 255)] << 16 |
        linearChannel[Int((color >> 8) & 255)] << 8 |
        linearChannel[Int(color & 255)]
    }

    // Each section gives its height, half-width, half-depth and fore/aft offset.
    static func section(_ rings: [SIMD4<Float>], at t: Float) -> SIMD4<Float> {
        let index = t * Float(rings.count - 1)
        let low = min(Int(index), rings.count - 2)
        return rings[low] + (rings[low + 1] - rings[low]) * (index - Float(low))
    }

    // Like `section`, but along a Catmull-Rom curve through the rings.
    static func curve(_ rings: [SIMD4<Float>], at t: Float) -> SIMD4<Float> {
        let f = t * Float(rings.count-1)
        let i = min(Int(f),rings.count-2), u = f-Float(i)
        let a0 = rings[max(i-1,0)], a1 = rings[i]
        let a2 = rings[i+1], a3 = rings[min(i+2,rings.count-1)]
        return a1 + 0.5*u*((a2-a0) + u*((2*a0-5*a1+4*a2-a3) + u*(3*a1-a0-3*a2+a3)))
    }

    // `detail` adds rows between the rings so a few rings can make a smooth form.
    static func shell(_ rings: [SIMD4<Float>], roundness: Float = 1, detail: Int = 1) -> SCNGeometry {
        surface(rows: (rings.count - 1) * detail, sides: 40) { a, t in
            let ring = curve(rings, at: t)
            let s = sin(a), c = cos(a)
            return [copysign(pow(abs(s), roundness), s) * ring.y, ring.x,
                    copysign(pow(abs(c), roundness), c) * ring.z + ring.w]
        }
    }

    static let face: SCNGeometry = {
        let rings: [SIMD4<Float>] = [
            [-0.297,0.009,0.016,0.072],[-0.287,0.070,0.098,0.070],[-0.254,0.149,0.169,0.056],
            [-0.204,0.223,0.217,0.036],[-0.135,0.301,0.264,0.025],[-0.045,0.365,0.296,0.010],
            [0.062,0.393,0.320,-0.003],[0.171,0.389,0.313,-0.015],[0.265,0.349,0.274,-0.018],
            [0.337,0.245,0.202,-0.022],[0.382,0.104,0.097,-0.021],[0.395,0.008,0.014,-0.020]]
        return surface(rows: 66, sides: 112, point: { a, t in
            let r = curve(rings, at: t)
            let x = sin(a) * r.y, y = r.x
            let front = max(0, cos(a))
            let nose = 0.076 * exp(-pow(x/0.069,2) - pow((y+0.047)/0.055,2))
            let bridge = 0.033 * exp(-pow(x/0.044,2) - pow((y-0.015)/0.116,2))
            let cheek = 0.012 * exp(-pow((abs(x)-0.24)/0.108,2) - pow((y+0.095)/0.072,2))
            return [x,y,r.w + r.z * cos(a) + front * (nose + bridge + cheek)]
        }, uv: { p, a in
            let u = cos(a) > 0 ? 0.5 + p.x / 0.88 : (a < 0 ? 0 : 1)
            return .init(x: CGFloat(u), y: CGFloat((0.385-p.y)/0.80))
        })
    }()

    // A tube swept along a cubic Bézier. `radius` gives its half-width and half-depth along the way;
    // `outside` sets which way the depth faces and must never run along the curve.
    static func sweep(_ points: [SIMD3<Float>], rows: Int = 30, sides: Int = 24, outside: SIMD3<Float> = [0,0,1],
                      radius: @escaping (Float) -> SIMD2<Float>,
                      color: ((Float, Float) -> UInt32)? = nil) -> SCNGeometry {
        surface(rows: rows, sides: sides, point: { a, t in
            let s = 1-t
            let center = points[0]*s*s*s + 3*points[1]*s*s*t + 3*points[2]*s*t*t + points[3]*t*t*t
            let tangent = simd_normalize(s*s*(points[1]-points[0]) + 2*s*t*(points[2]-points[1]) + t*t*(points[3]-points[2]))
            let widthAxis = simd_normalize(simd_cross(tangent,outside))
            let r = radius(t)
            return center + widthAxis * (sin(a)*r.x) + simd_cross(widthAxis,tangent) * (cos(a)*r.y)
        }, color: color)
    }

    // A swept, tapered volume with a broad ridge and a fine edge at its tip.
    static func lock(_ points: [SIMD3<Float>], width: Float, depth: Float,
                     outside: SIMD3<Float>, pigment: UInt32, tip: UInt32) -> SCNGeometry {
        sweep(points, rows: 38, sides: 36, outside: outside, radius: { t in
            let root = min(1,t/0.18)
            return [width,depth] * max(0.001,root*(2-root)) * pow(max(0.0001,sin(.pi*(0.28+0.72*t))),0.76)
        }, color: { a, t in
            let dip = max(0,(t-0.58)/0.42)
            let base = blendPigments(pigment,tip,dip * (2-dip))
            let lit = max(0,cos(a + 0.52 + 0.22*sin(3*t)))
            let ribbon = 0.19 * pow(lit,19) * sin(.pi*t)
            let reflected = blendPigments(base,0xF9B1CA,ribbon)
            let highlightAngle = a+0.23+0.32*t
            let streak = exp(-pow(highlightAngle/0.17,2) - pow((t-0.39)/0.18,4))
            let fleck = exp(-pow((highlightAngle-0.11)/0.15,2) - pow((t-0.65)/0.034,2))
            let enamel = blendPigments(reflected,0xF9CFE7,0.39*streak+0.50*fleck)
            return blendPigments(enamel,0x392846,0.23*pow(max(0,-cos(a)),2))
        })
    }
}

extension RanchArt {
    @discardableResult
    func keeperForm(_ parent: SCNNode, _ tint: UInt32, _ rings: [SIMD4<Float>],
                    roundness: Float = 1, detail: Int = 1, gloss: Bool = false) -> SCNNode {
        node(KeeperSculpt.shell(rings, roundness: roundness, detail: detail), tint, on: parent, gloss: gloss)
    }
}

extension RanchArt {
    func keeperStand() -> SCNNode {
        let stage = SCNNode()
        let rings: [SIMD4<Float>] = [
            [-0.236,0.01,0.01,0],[-0.232,0.71,0.50,0],[-0.211,0.87,0.59,0],
            [-0.154,1.01,0.665,0],[-0.109,1.014,0.667,0],[-0.092,1.029,0.673,0],
            [-0.043,1.036,0.676,0],[-0.011,1.012,0.659,0],[0,0.954,0.622,0],[0,0.002,0.002,0]]
        let lip: [UInt32] = [0x594750,0x68535C,0x86696D,0x997775,0x8E7074,0x9F807D,0xAD8D86,0xB69B90,0xB69E8F,0xB69E8F]
        func position(_ a: Float,_ t: Float) -> SIMD3<Float> {
            let r = KeeperSculpt.section(rings,at:t)
            let edge = 1 + 0.058*sin(3*a+0.6) + 0.030*cos(5*a-0.5) + 0.020*cos(2*a+0.4)
            let side = min(t*10,1)*max(0,1-pow(t/0.889,3))
            return [sin(a)*r.y*edge,r.x + 0.026*side*sin(3*a+0.41),cos(a)*r.z*edge]
        }
        let stone = KeeperSculpt.surface(rows:108,sides:72,point:position,color:{ a,t in
            let f = t*Float(rings.count-1), i = min(Int(f),rings.count-2)
            let point = position(a,t)
            let grain = 0.035+0.027*sin(3*a+point.z*5)
            let base = blendPigments(blendPigments(lip[i],lip[i+1],f-Float(i)),0xE1C4A8,grain)
            guard f >= 8 else { return base }
            let dx = (abs(point.x)-0.153)/0.148, dz = (point.z-0.072)/0.215
            return blendPigments(base,0x524450,0.39*exp(-dx*dx-dz*dz))
        })
        node(stone,0xFFFFFF,on:stage)
        crystal(stage,0xABD8C9,-0.79,0,-0.08,0.24,lean:0.18)
        mushroom(stage,0xC97A78,0.76,-0.16,0.205)
        return stage
    }
}
