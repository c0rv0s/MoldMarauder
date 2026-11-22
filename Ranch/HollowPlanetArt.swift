import SceneKit
import simd

extension RanchArt {
    /// The gas giant's thin blue atmosphere, seen on its limb against space.
    static let hollowHaze: UInt32 = 0x4A82D0
    /// The cloud tops sit well below the walkway, so it floats over them.
    static let hollowGasRadius = HollowTerrain.radius - 6

    func decorateHollow(_ root: SCNNode) {
        hollowSky(on: root)
        hollowGasGiant(on: root)
        hollowShell(on: root)
        hollowCrystals(on: root)
    }

    // MARK: Gas giant

    private func hollowGasGiant(on root: SCNNode) {
        let sphere = SCNSphere(radius: CGFloat(Self.hollowGasRadius))
        sphere.segmentCount = 152
        let ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.diffuse.contents = UIColor.white
        ink.setValue(NSNumber(value: UIAccessibility.isReduceMotionEnabled ? 0 : 1), forKey: "drifting")
        ink.shaderModifiers = [.fragment: Self.gasField + """
        #pragma arguments
        float drifting;
        #pragma body
        // Chart the walkway's own coordinates: x across the road, y along it.
        float3 o = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).xyz;
        float3 n = normalize(o);
        float turn = atan2(n.z, n.y) - 1.1;
        turn -= 6.2831853 * floor((turn + 3.1415927) / 6.2831853);
        float2 q = float2(asin(clamp(n.x, -1.0, 1.0)), turn + 1.1) * \(HollowTerrain.radius);
        float t = scn_frame.time * drifting;

        // Storms twist the cloud field around their eyes before it is painted.
        float nearest = 9.0;
        int storm = 0;
        for (int s = 0; s < 10; s++) {
            float4 st = hollowStorms[s];
            float2 scale = float2(st.z * 1.7, st.z);
            float2 e = (q - st.xy) / scale;
            float rr = length(e);
            if (rr < nearest) { nearest = rr; storm = s; }
            float ang = st.w * exp(-rr * rr * 1.3) * (1.0 + 0.2 * sin(t * 0.17 + float(s) * 1.9));
            float c = cos(ang), sn = sin(ang);
            q = st.xy + float2(c * e.x - sn * e.y, sn * e.x + c * e.y) * scale;
        }

        float2 p = float2(q.x * 0.085, q.y * 0.2);
        float2 w = float2(hollowGasFbm(p + float2(t * 0.03, 0.0)),
                          hollowGasFbm(p + float2(5.2, 1.3) - float2(t * 0.021, t * 0.008)));
        float2 r = float2(hollowGasFbm(p * 2.1 + 3.2 * w + float2(1.7, 9.2)),
                          hollowGasFbm(p * 2.1 + 3.2 * w + float2(8.3, 2.8 + t * 0.012)));
        // Calm zones alternate with turbulent belts as the road crosses the bands.
        float belt = 0.5 + 0.5 * sin(q.y * 0.061 + 1.3);
        float band = q.y * 0.0115 + 0.06 * sin(q.y * 0.027) + (0.22 + 0.5 * belt) * (r.y - 0.5) + 0.16 * (w.x - 0.5);
        float3 color = mix(hollowGasTone(band), hollowGasTone(band + 0.17), smoothstep(0.55, 0.9, r.x) * 0.45);

        // Fine flow lines follow the warped band contours, the way jet streams streak a gas giant.
        float lines = band * 24.0 + 0.8 * hollowGasFbm(p * 3.0 + 2.0 * r);
        float blur = saturate(fwidth(lines) * 2.5);
        float flow = mix(0.5 + 0.5 * sin(lines * 6.2831853), 0.5, blur);
        float dist = length(_surface.position);
        color *= 0.90 + 0.16 * flow;
        float curl = hollowGasFbm(p * 4.2 + 4.0 * r - float2(t * 0.02, 0.0));
        color = mix(color, float3(0.95, 0.97, 0.96), smoothstep(0.66, 0.9, curl) * (0.2 + 0.4 * belt) * (1.0 - blur));
        color = mix(color, color * float3(0.30, 0.42, 0.75), smoothstep(0.58, 0.86, w.y) * 0.5);

        float4 st = hollowStorms[storm];
        float eye = 1.0 - smoothstep(0.30, 0.62, nearest + 0.12 * (r.x - 0.5));
        float halo = exp(-pow((nearest - 0.70) * 6.0, 2.0));
        color = mix(color, st.w > 0.0 ? float3(0.70, 0.88, 0.95) : float3(0.15, 0.50, 0.62), halo * 0.55);
        color = mix(color, hollowStormCores[storm] * (0.78 + 0.44 * r.y), eye * 0.85);

        // Atmosphere thickens toward the close horizon of this small world.
        float3 normal = normalize((scn_node.modelViewTransform * float4(n, 0.0)).xyz);
        float graze = 1.0 - abs(dot(normal, normalize(_surface.position)));
        float air = max(smoothstep(40.0, 190.0, dist) * 0.6, smoothstep(0.75, 0.99, graze) * 0.9);
        color = mix(color, \(Self.shaderColor(Self.hollowHaze)), air * 0.85);
        _output.color = float4(pow(color, float3(2.2)), 1.0);
        """]
        sphere.firstMaterial = ink
        let gas = SCNNode(geometry: sphere)
        gas.name = "hollow-gas"
        gas.castsShadow = false
        root.addChildNode(gas)
    }

    private static let gasField = """
    float hollowGasHash(float2 p) {
        float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    float hollowGasNoise(float2 p) {
        float2 i = floor(p), f = fract(p);
        float2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hollowGasHash(i), hollowGasHash(i + float2(1.0, 0.0)), u.x),
                   mix(hollowGasHash(i + float2(0.0, 1.0)), hollowGasHash(i + float2(1.0, 1.0)), u.x), u.y);
    }
    float hollowGasFbm(float2 p) {
        float sum = 0.0, weight = 0.5;
        for (int k = 0; k < 3; k++) {
            sum += weight * hollowGasNoise(p);
            p = float2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + float2(3.1, 7.7);
            weight *= 0.5;
        }
        return sum / 0.875;
    }
    constant float3 hollowGasTones[7] = {
        float3(0.07, 0.13, 0.33), float3(0.14, 0.33, 0.64), float3(0.12, 0.53, 0.62),
        float3(0.63, 0.85, 0.87), float3(0.94, 0.90, 0.77), float3(0.84, 0.54, 0.25),
        float3(0.07, 0.13, 0.33)
    };
    float3 hollowGasTone(float t) {
        float u = fract(t) * 6.0;
        int i = min(int(u), 5);
        return mix(hollowGasTones[i], hollowGasTones[i + 1], smoothstep(0.2, 0.8, fract(u)));
    }
    // (across, along, size, spin): positive spin is a dark cyclone, negative a pale anticyclone.
    constant float4 hollowStorms[10] = {
        float4(-30.0, 14.0, 7.0, 2.2), float4(34.0, 40.0, 5.0, -2.0), float4(-42.0, 70.0, 11.0, 2.6),
        float4(27.0, 96.0, 6.0, -2.2), float4(-26.0, 128.0, 5.0, -1.8), float4(44.0, 150.0, 12.0, 2.4),
        float4(-38.0, 185.0, 8.0, -2.2), float4(30.0, 212.0, 6.0, 2.0), float4(-48.0, 250.0, 16.0, -2.6),
        float4(40.0, 270.0, 7.0, 2.2)
    };
    constant float3 hollowStormCores[10] = {
        float3(0.08, 0.15, 0.42), float3(0.94, 0.96, 0.95), float3(0.06, 0.12, 0.38),
        float3(0.93, 0.95, 0.92), float3(0.95, 0.93, 0.86), float3(0.08, 0.16, 0.44),
        float3(0.92, 0.96, 0.96), float3(0.07, 0.14, 0.40), float3(0.86, 0.46, 0.22),
        float3(0.08, 0.15, 0.42)
    };

    """

    private static func shaderColor(_ hex: UInt32) -> String {
        let c = [hex >> 16 & 255, hex >> 8 & 255, hex & 255].map { String(format: "%.3f", Double($0) / 255) }
        return "float3(\(c.joined(separator: ", ")))"
    }

    private func hollowSky(on root: SCNNode) {
        let sky = SCNSphere(radius: 348)
        sky.segmentCount = 48
        let ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.cullMode = .front
        ink.writesToDepthBuffer = false
        ink.diffuse.contents = UIColor.white
        ink.shaderModifiers = [.fragment: """
        #pragma body
        // Open space: stars, a faint galactic band, and the planet's thin blue limb.
        float3 o = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).xyz;
        float3 eye = (scn_node.inverseModelViewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
        float horizon = -sqrt(max(0.0, 1.0 - pow(\(Self.hollowGasRadius) / length(eye), 2.0)));
        float above = max(0.0, dot(normalize(o - eye), normalize(eye)) - horizon);
        float3 color = \(Self.shaderColor(Self.hollowHaze)) * exp(-above * 14.0) * 0.85;

        float3 dir = normalize(o);
        float galaxy = exp(-pow(dot(dir, normalize(float3(0.35, 0.55, -0.76))) * 3.2, 2.0));
        float dust = fract(sin(dot(floor(o * 0.6), float3(12.99, 78.23, 37.71))) * 43758.55);
        color += float3(0.05, 0.05, 0.09) * galaxy * (0.6 + 0.4 * dust);

        for (int layer = 0; layer < 2; layer++) {
            float3 sp = o * (layer == 0 ? 0.25 : 0.5);
            float3 cell = floor(sp);
            float3 h = fract(sin(float3(dot(cell, float3(127.1, 311.7, 74.7)), dot(cell, float3(269.5, 183.3, 246.1)),
                                       dot(cell, float3(113.5, 271.9, 124.6)))) * 43758.5453);
            float d = length(sp - (cell + 0.2 + 0.6 * h));
            float size = (layer == 0 ? 0.11 : 0.09) + 0.07 * h.z;
            float lit = step(layer == 0 ? 0.55 : 0.35 - 0.25 * galaxy, h.x) * (1.0 - smoothstep(0.0, size, d));
            float3 tint = mix(float3(0.75, 0.85, 1.0), float3(1.0, 0.9, 0.75), h.y);
            color += tint * lit * (layer == 0 ? 1.3 : 0.7) * saturate(above * 30.0);
        }
        _output.color = float4(pow(color, float3(2.2)), 1.0);
        """]
        sky.firstMaterial = ink
        let space = SCNNode(geometry: sky)
        space.renderingOrder = -10
        space.castsShadow = false
        root.addChildNode(space)
        for (type, shade, power) in [(SCNLight.LightType.ambient, UInt32(0xD4DCFF), CGFloat(555)),
                                     (.directional, 0xFFE9CC, 820), (.directional, 0xBCD4FF, 450)] {
            let lamp = SCNNode()
            lamp.light = SCNLight()
            lamp.light?.type = type
            lamp.light?.color = pigment(shade)
            lamp.light?.intensity = power
            lamp.eulerAngles = .init(-0.87, shade == 0xFFE9CC ? -0.75 : 2.24, 0)
            root.addChildNode(lamp)
        }
    }

    // MARK: Crystal walkway

    /// The walkway is a thin glass slab; everything below its deck is this far under the surface.
    static let hollowSlab: Float = 0.3

    private func hollowShell(on root: SCNNode) {
        var shell = ScenicMesh(painted: true)
        let cols = 56, stride = cols + 1
        let rows = Int((HollowTerrain.shoreEnd - HollowTerrain.shoreStart) * 1.65)
        var deck: [SIMD3<Float>] = [], rings: [Float] = []
        for row in 0...rows {
            let d = HollowTerrain.shoreStart + Float(row) / Float(rows) * (HollowTerrain.shoreEnd - HollowTerrain.shoreStart)
            rings.append(d)
            for col in 0...cols {
                let t = 2 * Float(col) / Float(cols) - 1
                let x = t * HollowTerrain.width(at: d, side: t < 0 ? -1 : 1)
                let p = TrailPoint(x, d)
                let grain = 0.50 + 0.30 * sin(x * 0.21 + d * 0.13) + 0.20 * cos(d * 0.071 - x * 0.17)
                let glass = blendPigments(0xDDF1F8, 0xCDE7F4, grain)
                let lane = min(1, max(0, (2.6 - abs(x)) * 0.6))
                deck.append(HollowTerrain.point(p))
                shell.vertex(deck.last!, normal: HollowTerrain.frame(p).act([0, 1, 0]), u: x, v: d,
                             color: blendPigments(glass, 0xF7FCFF, lane * 0.6))
                if row > 0 && col > 0 {
                    let i = UInt32(row * stride + col), step = UInt32(stride)
                    shell.quad(i - step - 1, i - 1, i - step, i)
                }
            }
        }
        for row in 0...rows {
            for col in 0...cols {
                func at(_ r: Int, _ c: Int) -> SIMD3<Float> { deck[min(rows, max(0, r)) * stride + min(cols, max(0, c))] }
                let n = simd_cross(at(row + 1, col) - at(row - 1, col), at(row, col + 1) - at(row, col - 1))
                let radial = simd_normalize(at(row, col))
                if simd_length_squared(n) > 1e-12 {
                    let face = simd_normalize(n)
                    shell.normals[row * stride + col] = SCNVector3(simd_dot(face, radial) < 0 ? -face : face)
                }
            }
        }
        // Underside and cut edges carry u ≥ 100 so the shader paints them as glass, not tiles.
        func below(_ p: SIMD3<Float>) -> SIMD3<Float> { p - simd_normalize(p) * Self.hollowSlab }
        func panel(_ corners: [SIMD3<Float>], u: [Float], v: [Float], outward: SIMD3<Float>, color: UInt32) {
            var normal = simd_normalize(simd_cross(corners[1] - corners[0], corners[2] - corners[0]))
            var order = Array(corners.indices)
            if simd_dot(normal, outward) < 0 { normal = -normal; order.reverse() }
            let first = UInt32(shell.vertices.count)
            for i in order { shell.vertex(corners[i], normal: normal, u: u[i], v: v[i], color: color) }
            shell.indices += [first, first + 1, first + 2, first, first + 2, first + 3]
        }
        for row in 0..<rows {
            for col in 0..<cols {
                let a = deck[row * stride + col], b = deck[row * stride + col + 1]
                let c = deck[(row + 1) * stride + col + 1], d = deck[(row + 1) * stride + col]
                panel([below(a), below(b), below(c), below(d)], u: [102, 102, 102, 102],
                      v: [rings[row], rings[row], rings[row + 1], rings[row + 1]], outward: -simd_normalize(a), color: 0x123459)
            }
            for col in [0, cols] {
                let a = deck[row * stride + col], d = deck[(row + 1) * stride + col]
                let middle = deck[row * stride + cols / 2]
                panel([a, d, below(d), below(a)], u: [100, 100, 101, 101], v: [rings[row], rings[row + 1], rings[row + 1], rings[row]],
                      outward: a - middle, color: 0x8FD8EE)
            }
        }
        for (row, toward) in [(0, Float(-1)), (rows, Float(1))] {
            for col in 0..<cols {
                let a = deck[row * stride + col], b = deck[row * stride + col + 1]
                let ahead = HollowTerrain.frame(HollowTerrain.chart(a)).act([0, 0, toward])
                panel([a, b, below(b), below(a)], u: [100, 100, 101, 101], v: [rings[row], rings[row], rings[row], rings[row]],
                      outward: ahead, color: 0x8FD8EE)
            }
        }
        let land = SCNNode(geometry: shell.geometry())
        land.name = "hollow-shell"
        land.geometry?.firstMaterial = crystalTileMaterial()
        root.addChildNode(land)
    }

    private func crystalTileMaterial() -> SCNMaterial {
        let ink = SCNMaterial()
        ink.lightingModel = .blinn
        ink.diffuse.contents = UIColor.white
        ink.specular.contents = UIColor(white: 0.85, alpha: 1)
        ink.shininess = 0.55
        ink.setValue(NSNumber(value: UIAccessibility.isReduceMotionEnabled ? 0 : 1), forKey: "twinkle")
        ink.shaderModifiers = [.surface: """
        float hollowTileHash(float2 p) {
            float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
            q += dot(q, q.yzx + 33.33);
            return fract((q.x + q.y) * q.z);
        }
        float2 hollowTileJitter(float2 p) {
            return 0.5 + 0.72 * (float2(hollowTileHash(p), hollowTileHash(p + 41.7)) - 0.5);
        }
        constant float3 hollowTileTints[5] = {
            float3(0.92, 0.97, 1.00), float3(0.70, 0.93, 0.98), float3(0.68, 0.96, 0.88),
            float3(0.80, 0.87, 1.00), float3(1.00, 0.86, 0.60)
        };
        #pragma arguments
        float twinkle;
        #pragma body
        float2 uv = _surface.diffuseTexcoord;
        float glass = step(50.0, uv.x);

        // Irregular crystal tiles: nearest cell, then distance to its border.
        float2 g = uv / 3.2;
        float2 cell = floor(g), f = fract(g);
        float2 mg = float2(0.0), mr = float2(0.0);
        float md = 8.0;
        for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
            float2 c = float2(i, j);
            float2 r = c + hollowTileJitter(cell + c) - f;
            float d = dot(r, r);
            if (d < md) { md = d; mr = r; mg = c; }
        }
        float edge = 8.0;
        for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
            float2 c = mg + float2(i, j);
            float2 r = c + hollowTileJitter(cell + c) - f;
            float2 dr = r - mr;
            if (dot(dr, dr) > 0.0001) edge = min(edge, dot(0.5 * (mr + r), normalize(dr)));
        }
        float2 id = cell + mg;
        float h = hollowTileHash(id), h2 = hollowTileHash(id + 17.0);

        // Each tile is a shallow cut gem: a flat table ringed by six tilted facets.
        float2 away = -mr;
        float sector = 6.2831853 / 6.0, spin = h2 * 6.2831853;
        float k = floor((atan2(away.y, away.x) + spin) / sector);
        float mid = (k + 0.5) * sector - spin;
        float2 slope = float2(cos(mid), sin(mid)) * 0.5 * (1.0 - glass);

        float3 N = _surface.normal;
        float3 dpx = dfdx(_surface.position), dpy = dfdy(_surface.position);
        float2 dux = dfdx(uv), duy = dfdy(uv);
        float3 c1 = cross(dpy, N), c2 = cross(N, dpx);
        float3 T = c1 * dux.x + c2 * duy.x, B = c1 * dux.y + c2 * duy.y;
        float basis = rsqrt(max(1e-12, max(dot(T, T), dot(B, B))));
        float3 tilt = normalize(float3(slope, 1.0));
        _surface.normal = normalize(T * basis * tilt.x + B * basis * tilt.y + N * tilt.z);

        float3 tint = hollowTileTints[h < 0.94 ? min(int(h * 4.255), 3) : 4];
        float facet = hollowTileHash(id * 3.1 + k);
        float3 body = tint * (0.82 + 0.2 * h2) * (0.84 + 0.3 * facet);
        float bevel = smoothstep(0.03, 0.06, edge) * (1.0 - smoothstep(0.06, 0.12, edge));
        float seam = 1.0 - smoothstep(0.02, 0.045, edge);
        float glint = 1.0 - smoothstep(0.0, 0.02, edge);
        float3 deck = mix(_surface.diffuse.rgb * body * (1.0 + 0.25 * bevel), float3(0.05, 0.11, 0.22), seam * 0.85);
        _surface.diffuse.rgb = mix(deck, _surface.diffuse.rgb * 0.6, glass);

        float fleckSeed = hollowTileHash(floor(uv * 6.0));
        float fleck = smoothstep(0.975, 1.0, fleckSeed) * (1.0 - smoothstep(0.05, 0.3, length(fract(uv * 6.0) - 0.5)));
        fleck *= 0.55 + 0.45 * sin(scn_frame.time * twinkle * 2.3 + fleckSeed * 60.0);
        float3 glow = (float3(0.36, 0.86, 1.0) * glint * 0.8 + tint * 0.05 + float3(1.0) * fleck * 0.8) * (1.0 - glass);
        // Light pipes through the slab: the cut edge glows, the underside carries the gas light.
        float side = 1.0 - step(101.5, uv.x);
        glow += glass * side * mix(float3(0.85, 0.97, 1.0), float3(0.30, 0.70, 0.90), saturate(uv.x - 100.0)) * 0.9;
        glow += glass * (1.0 - side) * float3(0.08, 0.20, 0.32);
        _surface.emission.rgb += glow;
        """]
        return ink
    }

    // MARK: Crystal formations

    private func hollowCrystals(on root: SCNNode) {
        var rng = TrailRandom(state: 7919)
        var forge = CrystalForge()
        func random(_ range: ClosedRange<Float>) -> Float { Float.random(in: range, using: &rng) }
        func palette() -> CrystalForge.Palette {
            CrystalForge.palettes[random(0...1) < 0.14 ? 3 : Int(random(0...2.99))]
        }
        func clear(_ d: Float, _ side: Float) -> Bool {
            abs(d - HollowTerrain.prison.y) > 13 && (side < 0 || abs(d - HollowTerrain.returnPortal.y) > 5)
                && d > HollowTerrain.shoreStart + 4 && d < HollowTerrain.shoreEnd - 4
        }

        // Clusters grow from the slab's rim and lean out over the drop.
        var distance = HollowTerrain.shoreStart + 4
        while distance < HollowTerrain.shoreEnd - 4 {
            for side: Float in [-1, 1] where random(0...1) < 0.6 {
                let along = distance + random(-2...2)
                guard clear(along, side) else { continue }
                let p = TrailPoint(side * HollowTerrain.width(at: along, side: side) * 0.975, along)
                let frame = HollowTerrain.frame(p)
                let size = random(0...1) < 0.15 ? random(4...6) : random(1.3...3)
                let tone = palette(), lean = side * random(0.25...0.6)
                forge.cluster(at: HollowTerrain.point(p, lift: -Self.hollowSlab * 0.6), frame: frame, size: size,
                              palette: tone, lean: lean, rng: &rng)
            }
            distance += random(5...8)
        }

        // Larger druses hang beneath the slab like icicles over the gas.
        distance = HollowTerrain.shoreStart + 6
        while distance < HollowTerrain.shoreEnd - 6 {
            let side: Float = random(0...1) < 0.5 ? -1 : 1
            let p = TrailPoint(side * HollowTerrain.width(at: distance, side: side) * random(0.55...0.9), distance)
            let frame = HollowTerrain.frame(p) * simd_quatf(angle: .pi, axis: [0, 0, 1])
            let tone = palette(), size = random(2.5...6.5), lean = -side * random(0.1...0.35)
            forge.cluster(at: HollowTerrain.point(p, lift: -Self.hollowSlab * 0.7), frame: frame, size: size,
                          palette: tone, lean: lean, splay: 0.3, rng: &rng)
            distance += random(4...7)
        }
        let formations = SCNNode(geometry: forge.mesh.geometry())
        formations.geometry?.firstMaterial = hollowCrystalMaterial()
        formations.castsShadow = false
        root.addChildNode(formations)
    }

    /// A druse of crystals in its own frame (y up), for set pieces such as the King's court.
    func hollowCrystalFormation(size: Float, palette: Int, lean: Float = 0, seed: UInt64) -> SCNNode {
        var rng = TrailRandom(state: seed)
        var forge = CrystalForge()
        forge.cluster(at: [0, -0.3, 0], frame: simd_quatf(angle: 0, axis: [0, 1, 0]), size: size,
                      palette: CrystalForge.palettes[palette % CrystalForge.palettes.count], lean: lean, rng: &rng)
        let node = SCNNode(geometry: forge.mesh.geometry())
        node.geometry?.firstMaterial = hollowCrystalMaterial()
        return node
    }

    /// Nine spires, one per Guardian, that ring the King's prison and break with it.
    func hollowPrisonCrown(radius: Float, height: Float) -> SCNNode {
        var forge = CrystalForge()
        let up = simd_quatf(angle: 0, axis: [0, 1, 0])
        var rng = TrailRandom(state: 977)
        for i in 0..<RiftJourney.guardianCount {
            let a = Float(i) * 2 * .pi / Float(RiftJourney.guardianCount)
            let out = SIMD3<Float>(cos(a), 0, sin(a))
            let tall = height * (i.isMultiple(of: 2) ? 0.78 : 0.56)
            forge.prism(base: out * radius - [0, 0.4, 0], axis: simd_normalize(out * 0.28 + [0, 1, 0]), length: tall,
                        radius: tall * 0.12, twist: a, palette: CrystalForge.palettes[4], crown: 0.24)
            forge.cluster(at: out * (radius + 0.5), frame: up * simd_quatf(angle: -a, axis: [0, 1, 0]), size: tall * 0.42,
                          palette: CrystalForge.palettes[i % 3], lean: 0.45, splay: 0.6, rng: &rng)
        }
        let node = SCNNode(geometry: forge.mesh.geometry())
        node.geometry?.firstMaterial = hollowCrystalMaterial()
        return node
    }

    private func hollowCrystalMaterial() -> SCNMaterial {
        let ink = SCNMaterial()
        ink.lightingModel = .blinn
        ink.diffuse.contents = UIColor.white
        ink.specular.contents = UIColor(white: 0.95, alpha: 1)
        ink.shininess = 0.62
        ink.shaderModifiers = [.surface: """
        #pragma body
        float facing = saturate(dot(_surface.normal, normalize(-_surface.position)));
        float rim = pow(1.0 - facing, 2.2);
        float rise = _surface.diffuseTexcoord.y;
        float3 tone = _surface.diffuse.rgb;
        _surface.emission.rgb += tone * (0.12 + 0.6 * rim) + tone * smoothstep(0.6, 1.0, rise) * 0.5;
        """]
        return ink
    }
}

/// Faceted quartz-like crystals with flat-shaded faces, batched into one mesh.
private struct CrystalForge {
    typealias Palette = (root: UInt32, body: UInt32, crown: UInt32)
    /// Ice blues and sea-glass greens echo the gas bands; citrine picks up its amber belts.
    static let palettes: [Palette] = [
        (0x0E3A5C, 0x5CCDE4, 0xF0FFFF),
        (0x183A78, 0x86AEF2, 0xF5F8FF),
        (0x0D4A4A, 0x58DCC0, 0xEFFFF8),
        (0x8A5A1C, 0xFFCB6E, 0xFFF7E0),
        (0x2C1E6B, 0x9A78F0, 0xF2E6FF),
    ]

    var mesh = ScenicMesh(painted: true)

    private mutating func face(_ points: [SIMD3<Float>], _ colors: [UInt32], _ rise: [Float], outward: SIMD3<Float>) {
        var normal = simd_normalize(simd_cross(points[1] - points[0], points[2] - points[0]))
        var order = Array(points.indices)
        if simd_dot(normal, outward) < 0 { normal = -normal; order.reverse() }
        let first = UInt32(mesh.vertices.count)
        for i in order { mesh.vertex(points[i], normal: normal, u: 0, v: rise[i], color: colors[i]) }
        for i in 1..<UInt32(points.count - 1) { mesh.indices += [first, first + i, first + i + 1] }
    }

    mutating func prism(base: SIMD3<Float>, axis: SIMD3<Float>, length: Float, radius: Float, twist: Float,
                        palette: Palette, sides: Int = 6, crown: Float = 0.3) {
        let up = simd_normalize(axis)
        let side = simd_normalize(simd_cross(up, abs(up.y) < 0.9 ? [0, 1, 0] : [1, 0, 0]))
        let other = simd_cross(up, side)
        let shoulder = base + up * length * (1 - crown)
        let apex = base + up * length
        let corners = (0..<sides).map { k -> SIMD3<Float> in
            let a = twist + Float(k) * 2 * .pi / Float(sides)
            let r = radius * (1 + 0.16 * sin(Float(k) * 2.3 + twist * 1.7))
            return (side * cos(a) + other * sin(a)) * r
        }
        let lower = blendPigments(palette.root, palette.body, 0.25)
        for k in 0..<sides {
            let a = corners[k], b = corners[(k + 1) % sides]
            let outward = simd_normalize(a + b)
            let shade = 0.82 + 0.18 * sin(Float(k) * 1.9 + twist)
            let body = blendPigments(0x000000, palette.body, shade)
            face([base + a, base + b, shoulder + b * 0.9, shoulder + a * 0.9], [lower, lower, body, body],
                 [0, 0, 1 - crown, 1 - crown], outward: outward)
            face([shoulder + a * 0.9, shoulder + b * 0.9, apex], [body, body, palette.crown], [1 - crown, 1 - crown, 1],
                 outward: simd_normalize(outward + up * 0.6))
        }
    }

    mutating func cluster(at anchor: SIMD3<Float>, frame: simd_quatf, size: Float, palette: Palette,
                          lean: Float, splay: Float = 0.75, rng: inout TrailRandom) {
        func random(_ range: ClosedRange<Float>) -> Float { Float.random(in: range, using: &rng) }
        let count = Int(random(5...9))
        let spin = random(0...6.28)
        for i in 0..<count {
            let main = i == 0
            let around = spin + Float(i) * 2.4
            let tilt = main ? abs(lean) * 0.6 : random(splay / 3...splay)
            let heading = main ? (lean < 0 ? Float.pi : 0) : around
            let local = SIMD3<Float>(sin(tilt) * cos(heading), cos(tilt), sin(tilt) * sin(heading))
            let length = size * (main ? 1 : random(0.3...0.7))
            let offset = SIMD3<Float>(cos(around), 0, sin(around)) * (main ? 0 : size * random(0.04...0.14))
            prism(base: anchor + frame.act(offset), axis: frame.act(local), length: length,
                  radius: length * (main ? 0.15 : random(0.10...0.16)), twist: random(0...6.28),
                  palette: palette, sides: 6, crown: random(0.18...0.3))
        }
    }
}
