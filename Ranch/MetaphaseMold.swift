import SceneKit
import UIKit
import simd

/// The Metaphase is a bismuth hopper crystal from four dimensions. Every block is a 4D box that turns
/// in the x–w plane, and the mesh is only its 3D slice at w ≈ 0: blocks stretch, thin out and blink
/// in and out of our space without moving through it. The iridescent terraces are the slice of 4D
/// hopper steps, so they shift as the hidden axis turns. Walking turns the slice as well.
enum Hypercrystal {
    struct Block {
        let center: SIMD4<Float>
        let half: SIMD4<Float>
        let tint: Float
    }

    static let blocks: [Block] = [
        .init(center: [0, 0.64, 0, 0], half: [0.56, 0.58, 0.46, 0.46], tint: 0),
        .init(center: [-0.60, 0.26, 0.08, -0.30], half: [0.20, 0.22, 0.30, 0.26], tint: 0.46),
        .init(center: [-0.40, 1.30, 0.06, 0.32], half: [0.16, 0.10, 0.20, 0.24], tint: 0.91),
        .init(center: [0.10, 1.38, -0.10, 0.15], half: [0.36, 0.20, 0.34, 0.30], tint: 0.37),
        .init(center: [-0.14, 1.70, -0.12, -0.30], half: [0.17, 0.14, 0.17, 0.22], tint: 0.71),
        .init(center: [0.46, 1.30, 0.12, -0.35], half: [0.16, 0.12, 0.16, 0.20], tint: 0.19),
        .init(center: [-0.72, 0.92, -0.12, 0.25], half: [0.22, 0.26, 0.28, 0.25], tint: 0.55),
        .init(center: [0.70, 0.52, -0.05, -0.20], half: [0.24, 0.30, 0.32, 0.26], tint: 0.83),
        .init(center: [0, 0.80, -0.58, 0.40], half: [0.48, 0.48, 0.16, 0.30], tint: 0.28),
        .init(center: [-1.0, 1.42, 0.05, -0.10], half: [0.11, 0.11, 0.11, 0.16], tint: 0.62),
        .init(center: [0.98, 1.20, 0, 0.35], half: [0.10, 0.10, 0.10, 0.18], tint: 0.09),
    ]

    /// How far the slice drifts off w = 0, and how fast the crystal turns.
    static let drift: Float = 0.2
    private static let speed = UIAccessibility.isReduceMotionEnabled ? "0.0" : "1.0"

    /// Slice x where a 4D box spans |k·x + b − c| ≤ h, or nil if none does.
    static func span(_ k: Float, _ b: Float, _ c: Float, _ h: Float) -> ClosedRange<Float>? {
        if abs(k) < 1e-4 { return abs(b - c) <= h ? -.greatestFiniteMagnitude ... .greatestFiniteMagnitude : nil }
        let (s, t) = ((c - h - b) / k, (c + h - b) / k)
        return min(s, t)...max(s, t)
    }

    /// The x range the block's slice covers over a whole turn, for culling and framing.
    static func reach(_ block: Block) -> ClosedRange<Float> {
        var low = block.center.x, high = block.center.x
        for step in 0..<256 {
            let angle = Float(step) * 2 * .pi / 256
            for w in [-drift, 0, drift] {
                guard let a = span(cos(angle), w * sin(angle), block.center.x, block.half.x),
                      let b = span(-sin(angle), w * cos(angle), block.center.w, block.half.w),
                      max(a.lowerBound, b.lowerBound) < min(a.upperBound, b.upperBound) else { continue }
                low = min(low, max(a.lowerBound, b.lowerBound))
                high = max(high, min(a.upperBound, b.upperBound))
            }
        }
        return low...high
    }

    // Both shaders turn the crystal the same way: by time, plus how far the mold has walked.
    private static func phase(_ name: String) -> String { """
        float2 \(name)(float4x4 model, float time) {
            float t = (time * 0.42 + (model[3].x * 0.83 + model[3].z * 0.57) * 0.9) * \(speed);
            return float2(t, \(drift) * sin(t * 0.69));
        }
        """ }

    private static let arguments = """
        #pragma arguments
        float4 blockCenter;
        float4 blockHalf;
        float blockTint;
        """

    private static let slice = """
        \(phase("metaphaseTurn"))
        float2 metaphaseSpan(float k, float b, float c, float h) {
            if (abs(k) < 1e-4) { return abs(b - c) <= h ? float2(-1e4, 1e4) : float2(1.0, -1.0); }
            float2 s = float2(c - h - b, c + h - b) / k;
            return float2(min(s.x, s.y), max(s.x, s.y));
        }
        \(arguments)
        #pragma body
        float2 turn = metaphaseTurn(scn_node.modelTransform, scn_frame.time);
        float ca = cos(turn.x), sa = sin(turn.x);
        // A slice point (x, w) sits at (x·cos + w·sin, w·cos − x·sin) in the crystal's own frame.
        float2 a = metaphaseSpan(ca, turn.y * sa, blockCenter.x, blockHalf.x);
        float2 b = metaphaseSpan(-sa, turn.y * ca, blockCenter.w, blockHalf.w);
        float lo = max(a.x, b.x), hi = min(a.y, b.y);
        float3 low = float3(lo, blockCenter.y - blockHalf.y, blockCenter.z - blockHalf.z);
        float3 size = hi > lo ? float3(hi - lo, blockHalf.y * 2.0, blockHalf.z * 2.0) : float3(0.0);
        _geometry.position.xyz = low + (_geometry.position.xyz + 0.5) * size;
        """

    private static let film = """
        \(phase("metaphaseFilm"))
        constant float3 bismuthOxide[6] = {
            float3(0.98, 0.74, 0.20), float3(0.92, 0.20, 0.58), float3(0.46, 0.14, 0.84),
            float3(0.12, 0.30, 0.92), float3(0.06, 0.74, 0.66), float3(0.98, 0.74, 0.20)
        };
        float3 bismuthTarnish(float t) {
            float u = fract(t) * 5.0;
            int i = int(u);
            return mix(bismuthOxide[i], bismuthOxide[i + 1], smoothstep(0.0, 1.0, fract(u)));
        }
        \(arguments)
        #pragma body
        float2 turn = metaphaseFilm(scn_node.modelTransform, scn_frame.time);
        float ca = cos(turn.x), sa = sin(turn.x);
        float3 p = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).xyz;
        float3 n = abs((scn_node.inverseModelViewTransform * float4(_surface.normal, 0.0)).xyz);
        float4 e = float4(p.x * ca + turn.y * sa, p.y, p.z, turn.y * ca - p.x * sa);
        float4 q = abs(e - blockCenter) / blockHalf;
        // Hopper terraces step in from each face's rim; on x faces the hidden axis tints them instead.
        float ring = n.x > n.y && n.x > n.z ? max(q.y, q.z) : n.y > n.z ? max(max(q.x, q.z), q.w) : max(max(q.x, q.y), q.w);
        float steps = 9.0;
        float terrace = fract(min(ring, 0.999) * steps);
        float level = floor(min(ring, 0.999) * steps) / steps;
        float facing = 1.0 - saturate(dot(_surface.normal, normalize(-_surface.position)));
        float3 oxide = bismuthTarnish(blockTint + level * 1.1 + e.w * 0.45 + facing * 0.35 + scn_frame.time * 0.015 * \(speed));
        float lip = smoothstep(0.80, 0.97, terrace) * (1.0 - smoothstep(0.97, 1.0, terrace));
        float groove = 1.0 - smoothstep(0.0, 0.10, terrace);
        // Hopper faces sink toward the middle, so inner terraces sit darker than the rim.
        oxide *= 0.62 + 0.38 * ring;
        oxide = mix(oxide, float3(1.0, 0.93, 0.74), lip * 0.6) * (1.0 - groove * 0.65);
        _surface.diffuse = float4(oxide * 0.85, 1.0);
        _surface.emission = float4(oxide * (0.06 + facing * 0.22), 1.0);
        """

    static let geometries: [SCNGeometry] = {
        let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0)
        return blocks.map { block in
            let geometry = SCNGeometry(sources: box.sources, elements: box.elements)
            let reach = reach(block)
            geometry.boundingBox = (SCNVector3(reach.lowerBound, block.center.y - block.half.y, block.center.z - block.half.z),
                                    SCNVector3(reach.upperBound, block.center.y + block.half.y, block.center.z + block.half.z))
            let finish = SCNMaterial()
            finish.lightingModel = .blinn
            finish.specular.contents = UIColor(white: 0.9, alpha: 1)
            finish.shininess = 0.75
            finish.shaderModifiers = [.geometry: slice, .surface: film]
            finish.setValue(NSValue(scnVector4: SCNVector4(block.center.x, block.center.y, block.center.z, block.center.w)), forKey: "blockCenter")
            finish.setValue(NSValue(scnVector4: SCNVector4(block.half.x, block.half.y, block.half.z, block.half.w)), forKey: "blockHalf")
            finish.setValue(NSNumber(value: block.tint), forKey: "blockTint")
            geometry.firstMaterial = finish
            return geometry
        }
    }()
}

extension RanchArt {
    func metaphaseMold(_ root: SCNNode) {
        for geometry in Hypercrystal.geometries { root.addChildNode(SCNNode(geometry: geometry)) }
        let face = SCNNode()
        placeMoldFace(.metaphase, on: face, eyes: [0, 0.72, 0.60], scale: 0.74)
        root.addChildNode(face.flattenedClone())
    }

    /// A flat afterimage of the crystal's front silhouette, left behind as a Guardian moves.
    func metaphaseTrace(_ tone: UInt32) -> SCNNode {
        let path = UIBezierPath()
        path.usesEvenOddFillRule = true
        let points: [CGPoint] = [.init(x: -0.62, y: 0.06), .init(x: 0.62, y: 0.06), .init(x: 0.62, y: 1.18),
                                 .init(x: 0.46, y: 1.18), .init(x: 0.46, y: 1.58), .init(x: -0.26, y: 1.58),
                                 .init(x: -0.26, y: 1.18), .init(x: -0.62, y: 1.18)]
        for (index, point) in points.enumerated() {
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.close()
        for (index, point) in points.reversed().enumerated() {
            let inset = CGPoint(x: point.x * 0.87, y: 0.82 + (point.y - 0.82) * 0.87)
            if index == 0 { path.move(to: inset) } else { path.addLine(to: inset) }
        }
        path.close()
        let geometry = SCNShape(path: path, extrusionDepth: 0.025)
        let ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.diffuse.contents = pigment(tone)
        ink.isDoubleSided = true
        ink.writesToDepthBuffer = false
        geometry.firstMaterial = ink
        let echo = SCNNode(geometry: geometry)
        echo.categoryBitMask = 2
        echo.castsShadow = false
        echo.isHidden = true
        return echo
    }
}
