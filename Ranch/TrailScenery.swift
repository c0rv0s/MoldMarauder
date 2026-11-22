import SceneKit
import UIKit
import simd

struct TrailObstacle {
    let at: TrailPoint
    let radius: Float
    var metric = TrailPoint(repeating:1)

    func blocks(_ point: TrailPoint, clearance: Float) -> Bool {
        simd_length_squared((at-point)*metric) < (radius+clearance)*(radius+clearance)
    }
}

struct TrailScenery {
    let root: SCNNode
    let gates: [Int: SCNNode]
    let obstacles: [TrailObstacle]
    let cover: [SCNNode]
    var lowStones: [TrailObstacle] = []
    var foliage: TrailFoliage? = nil
}

struct TrailRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 2862933555777941757 &+ 3037000493
        return state
    }
}

extension RanchArt {
    func scenery(for map: TrailMap, sealed: Bool) -> TrailScenery {
        let root = SCNNode()
        let habitat: Habitat? = if case .field(let h) = map.site { h } else { nil }
        let palette = habitat?.palette ?? HabitatPalette(
            0x6A8CA5, 0x78AEC2, 0x83AA76, 0xBAD488, 0x777386, 0xDBBB8D, [0xF39CAE, 0xD7ADF4, 0x73D5A8], 0xF4D49D)
        var rng = TrailRandom(state: UInt64((habitat.flatMap { Habitat.allCases.firstIndex(of: $0) } ?? 14) + 3647))
        let clearance = TrailRockClearance(map: map)
        var controls: [Int: SCNNode] = [:]
        var obstacles: [TrailObstacle] = []
        let extras = SCNNode()
        root.addChildNode(extras)
        atmosphere(extras, map: map, habitat: habitat, palette: palette, clearance: clearance, rng: &rng)
        for area in map.areas {
            let origin = SCNVector3(area.center.x, area.height, area.center.y)
            let moving = SCNNode()
            let floor = SCNNode()
            var terrain = SCNMatrix4MakeTranslation(origin.x,origin.y,origin.z)
            terrain.m12 = area.grade.x
            terrain.m32 = area.grade.y
            moving.transform = terrain
            root.addChildNode(moving)
            bank(floor, area: area, palette: palette, habitat: habitat, clearance: clearance)
            let tracks = map.tracks(in: area)
            let woodland = habitat == nil || [.forest,.cave,.yurt].contains { $0 == habitat }
            for track in tracks { dirt(floor, track: track, palette: palette, woodland: woodland) }
            scatter(floor, area: area, map: map, palette: palette, habitat: habitat, clearance: clearance, rng: &rng)
            let blockers = landmarks(floor, moving: moving, area: area, palette: palette, habitat: habitat,
                                      clearance: clearance, sealed: sealed)
            if area.id == 0 {
                let yard = SCNNode(), yardMoving = SCNNode()
                yard.simdPosition = [TrailMap.ranchCenter.x-area.center.x,0,TrailMap.ranchCenter.y-area.center.y]
                yardMoving.simdPosition = yard.simdPosition
                floor.addChildNode(yard)
                moving.addChildNode(yardMoving)
                let props = landmarks(yard,moving:yardMoving,area:area,palette:palette,habitat:nil,clearance:clearance,sealed:sealed)
                obstacles += props.map { .init(at:$0.at+TrailMap.ranchCenter,radius:$0.radius) }
            }
            districtGrove(floor,area:area,palette:palette,habitat:habitat,tracks:tracks,rng:&rng)
            obstacles += blockers.map { TrailObstacle(at: area.center + $0.at, radius: $0.radius) }
            meadow(moving,area:area,palette:palette,site:map.site,tracks:tracks,blockers:blockers,
                   nests:map.wildlife,crossings:map.crossings,rng:&rng)
            for nest in map.wildlife where nest.area == area.id && nest.behavior == .canopy {
                let point = nest.position - area.center
                let trunk = point + [0.20, -0.95]
                if habitat == .space {
                    antenna(floor, trunk.x, trunk.y, color: palette.accent)
                } else if habitat == .cave || habitat == .rift {
                    let cover = coverPatch(on: moving, at: trunk, height: 2.45)
                    mushroom(cover, palette.flora[nest.kind.rawValue % 3], 0, 0, 2.9)
                } else {
                    let crown = SCNNode()
                    crown.name = "canopy:\(nest.id)"
                    moving.addChildNode(crown)
                    shadedTree(crown, palette.flora[nest.kind.rawValue % 3], trunk.x, trunk.y, 1.60, flowering: habitat == .forest)
                }
                obstacles.append(.init(at: area.center + trunk, radius: 0.63))
            }
            for mark in map.markers where mark.area == area.id {
                trailTarget("note:\(mark.id)", on: moving) { sign in
                    self.sign(sign, x: mark.at.x - area.center.x, z: mark.at.y - area.center.y, tint: palette.accent)
                }
            }
            let ground = floor.flattenedClone()
            ground.transform = terrain
            root.addChildNode(ground)
        }
        for crossing in map.crossings {
            let built = bridge(crossing, cost: map.areas[crossing.area].cost, palette: palette, habitat: habitat)
            root.addChildNode(built.deck.flattenedClone())
            if map.areas[crossing.area].cost > 0 {
                root.addChildNode(built.gate)
                controls[crossing.area] = built.gate
            }
        }
        var cover: [SCNNode] = []
        root.enumerateChildNodes { node, _ in
            if node.name == "trail-cover" { cover.append(node) }
        }
        return TrailScenery(root: root, gates: controls, obstacles: obstacles, cover: cover)
    }

    private func atmosphere(_ root: SCNNode, map: TrailMap, habitat: Habitat?,
                            palette: HabitatPalette, clearance: TrailRockClearance, rng: inout TrailRandom) {
        let sky = [.space, .dream, .rift].contains { $0 == habitat }
        let level: Float = sky ? -9.5 : -2.24
        let plane = SCNPlane(width:1550,height:1550)
        let material: SCNMaterial
        if sky {
            material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = trailTexture(palette,water:true)
        } else {
            material = streamMaterial(palette.water,flowing:false)
            material.diffuse.contents = trailTexture(palette,water:true)
        }
        plane.firstMaterial = material
        let water = SCNNode(geometry:plane)
        water.eulerAngles.x = -.pi / 2
        water.position = .init(0,level,-13)
        water.castsShadow = false
        root.addChildNode(water)
        if !sky && habitat != .apartment {
            shoreRipples(root,map:map,level:level,tint:0x6FC6D0,foam:0xD1E9EA)
        }

        let distant = SCNNode()
        for index in 0..<41 {
            let x = Float.random(in: -65...65, using: &rng)
            let z = Float.random(in: -53...34, using: &rng)
            let point = TrailPoint(x,z)
            guard !map.areas.contains(where: { $0.contains(point, inset: -4.0) }),
                  !map.crossings.contains(where: {
                      let t = $0.lineProgress(point)
                      return (0...1).contains(t) && simd_distance($0.point(at: t), point) < 4
                  }) else { continue }
            let size = Float.random(in: 0.74...2.25, using: &rng)
            switch habitat {
            case .cave:
                guard clearance.fits(at: point, radius: TrailRockClearance.footprint(size * 2.8, size * 2.4, size * 1.85)) else { continue }
                rock(distant, index.isMultiple(of: 3) ? 0x465671 : 0x374A68, x, -1.2, z,
                     size * 2.8, size * 2.4, size * 1.85, turn: x)
                if index.isMultiple(of: 3) { crystal(distant, 0x82CFDE, x + 0.6, -0.15, z + 0.6, size * 1.2, lean: 0.24) }
                if index.isMultiple(of: 5) { mushroom(distant, 0x806EB3, x, z, size * 1.4) }
            case .apartment:
                let h = Float(index % 5 + 2) * 2.1
                house(distant, x: x, z: z, scale: size * 0.65, height: h, wall: 0x71627E, roof: 0x563F72)
            case .yurt:
                if index.isMultiple(of: 2), clearance.fits(at: point, radius: size * 6.2 * 0.57) {
                    peak(distant, x: x, y: -3, z: z, height: size * 6.2, color: 0x777AA2, snow: 0xDDDCE8)
                }
            case .dream:
                for j in 0..<3 {
                    oval(distant, index.isMultiple(of: 2) ? 0xD4BBDE : 0xAEA5D9, x + Float(j - 1) * size,
                         -5.1 + Float(j % 2) * 0.7, z, size * 1.2, size * 0.71, size)
                }
            case .space, .rift:
                if index.isMultiple(of: 2), clearance.fits(at: point, radius: size * 1.48) {
                    rock(distant, palette.cliff, x, -3.9, z, size, size * 1.3, size, turn: z)
                }
                oval(distant, palette.accent, x, Float(index % 4) - 2.1, z, 0.08, 0.08, 0.08, glow: true)
            default:
                let ring = hoop(distant, palette.accent, CGFloat(size * 1.15), 0.036, x, -2.46, z)
                ring.opacity = 0.52
                ring.scale.z = 0.70
                if index.isMultiple(of: 6), clearance.fits(at: point, radius: size * 2.35) {
                    rock(distant, palette.cliff, x, -2, z, size * 1.7, size, size * 1.5, turn: x)
                }
            }
        }
        if habitat == .yurt {
            let hues: [UInt32] = [0x9C9CB9,0x9C94BC,0xB7ABBA]
            for band in 0..<2 {
                for i in 0..<11 {
                    let x = Float(i-5)*14.7 + Float(band)*5.8
                    let z = Float(-57-band*16) + sin(Float(i)*2.6)*5.1
                    let height = Float.random(in:13...22,using:&rng) + Float(band)*3.5
                    let width = Float.random(in:8.7...13.5,using:&rng)
                    if !map.areas.contains(where:{ $0.contains([x,z],inset:-width) }),
                       clearance.fits(at: [x,z], radius: TrailRockClearance.footprint(width,height,7.9)) {
                        rock(distant,hues[(i+band)%3],x,height*0.22-2,z,width,height,7.9,turn:Float(i)*0.49)
                    }
                }
            }
        } else if habitat == .forest {
            for (i,point) in [(-25.4,-10.0),(-18.6,-24.3),(25,-15.8),(33,-24.0),(-4,-21.0)].enumerated() {
                let x = Float(point.0), z = Float(point.1)
                guard !map.areas.contains(where:{ $0.contains([x,z],inset:-6.1) }),
                      clearance.fits(at: [x,z], radius: TrailRockClearance.footprint(6.1,3.7,4.79)) else { continue }
                rock(distant,palette.cliff,x,-1.12,z,6.1,3.7,4.79,turn:Float(i)*0.9)
                let grove = SCNNode()
                grove.position.y = 2.05
                paintedPlant("BellTree", on: grove, x: x, z: z, height: 10, width: 10, mirror: i.isMultiple(of: 2))
                distant.addChildNode(grove)
            }
        }
        root.addChildNode(distant.flattenedClone())
    }

    private func bank(_ root: SCNNode, area: TrailArea, palette: HabitatPalette, habitat: Habitat?,
                      clearance: TrailRockClearance) {
        let deck = habitat == .apartment || (habitat == .yacht && area.id == 1)
        let lower: UInt32 = deck ? (habitat == .yacht ? 0xA07376 : 0x4C405A) : palette.cliff
        let rim: UInt32 = deck ? (habitat == .yacht ? 0xFFE6BF : 0xB59CB7) : palette.fringe
        let top: UInt32 = deck ? (habitat == .yacht ? 0xDBA779 : 0xB8A9AB) : palette.ground
        let bottomDepth: CGFloat = if habitat == .space || habitat == .dream || habitat == .rift { 6.7 }
        else if habitat == .apartment { 6.3 }
        else { 3.4 }
        let layers: [(Float,CGFloat,Float,UInt32)]
        if deck {
            layers = [
                (-Float(bottomDepth)*0.53,bottomDepth,0.98,lower),
                (-0.39,0.57,1.025,rim), (-0.13,0.23,1.025,top)
            ]
        } else {
            bankside(root,area:area,tint:lower,depth:max(Float(bottomDepth),area.height+6))
            layers = [(-0.12,0.23,1.026,top)]
        }
        for (y, depth, width, tint) in layers {
            let shape = SCNShape(path:border(area:area,radius:area.radius*width,regular:deck),extrusionDepth:depth)
            shape.chamferRadius = depth > 1 ? 0.48 : 0.075
            let part = node(shape,tint,at:.init(0,y,0),on:root)
            part.eulerAngles.x = -.pi/2
            if tint == top, let surface = material(tint).copy() as? SCNMaterial {
                if habitat == nil || [.forest,.cave,.yurt].contains(where: { $0 == habitat }) {
                    surface.diffuse.contents = UIImage(named: "WoodlandMoss")
                    surface.diffuse.wrapS = .repeat
                    surface.diffuse.wrapT = .repeat
                    surface.diffuse.contentsTransform = SCNMatrix4MakeScale(area.radius.x*0.36,area.radius.y*0.36,1)
                } else {
                    surface.diffuse.contents = trailTexture(palette,water:false,top:top,decking:deck)
                }
                surface.diffuse.mipFilter = .linear
                shape.firstMaterial = surface
            }
        }

        for index in 0..<23 where !deck {
            let angle = Float(index) * Float.pi * 2 / 23
            let size = 0.32 + Float(index % 4) * 0.22
            let radius = shoreWave(angle,area:area)
            let x = cos(angle) * area.radius.x * radius, z = sin(angle) * area.radius.y * radius
            if clearance.fits(at: area.center + [x,z], radius: size * 2.02) {
                rock(root,index.isMultiple(of:3) ? blendPigments(lower,rim,0.54) : lower,x,-0.54,z,
                     size*1.47,size*0.68,size,turn:angle)
            }
        }
        if deck {
            for index in 0..<24 {
                let a = Float(index) * Float.pi / 12
                let x = cos(a) * area.radius.x * 0.96
                let z = sin(a) * area.radius.y * 0.96
                let point = area.center + SIMD2(x,z)
                if towardCrossing(point, area: area) { continue }
                beam(root, rim, [x,-0.12,z], [x,0.64,z], 0.065)
                oval(root, palette.accent, x, 0.71, z, 0.087, 0.073, 0.087, glow: true)
            }
        }
    }

    private func towardCrossing(_ point: TrailPoint, area: TrailArea) -> Bool {
        let offset = simd_normalize(point - area.center)
        let approximate: SIMD2<Float> = area.id == 0 ? [0,-1] : simd_normalize(-area.center)
        return simd_dot(offset, approximate) > 0.78
    }

    private func border(area: TrailArea, radius: TrailPoint, regular: Bool) -> UIBezierPath {
        let path = UIBezierPath()
        path.flatness = 0.04
        for index in 0..<90 {
            let a = Float(index) * Float.pi / 45
            let ripple = regular ? 1.0 : shoreWave(-a,area:area)
            let point = CGPoint(x: CGFloat(cos(a) * radius.x * ripple), y: CGFloat(sin(a) * radius.y * ripple))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.close()
        return path
    }

    private func trailTexture(_ palette: HabitatPalette, water: Bool, top: UInt32 = 0, decking: Bool = false) -> UIImage {
        var rng = TrailRandom(state: UInt64(water ? palette.water : top))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 512, height: 512)
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(pigment(water ? palette.water : top).cgColor)
            cg.fill(.init(origin: .zero, size: size))
            for i in 0..<32 {
                let x = CGFloat.random(in: -30...550, using: &rng)
                let y = CGFloat.random(in: -30...550, using: &rng)
                let radius = CGFloat.random(in: 37...145, using: &rng)
                let color: UInt32
                if i.isMultiple(of:3) { color = water ? 0x65BFDC : palette.background }
                else if !water && i.isMultiple(of:4) { color = palette.flora[(i/4)%3] }
                else { color = palette.fringe }
                let stops = [pigment(color, alpha: water ? 0.22 : 0.28).cgColor, pigment(color, alpha: 0).cgColor] as CFArray
                guard let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops, locations: [0,1]) else { continue }
                cg.drawRadialGradient(fade, startCenter: .init(x: x, y: y), startRadius: 0,
                                      endCenter: .init(x: x, y: y), endRadius: radius, options: [])
            }
            if decking {
                for x in stride(from: 0, to: 512, by: 13) {
                    cg.setFillColor(pigment(palette.cliff, alpha: 0.38).cgColor)
                    cg.fill(.init(x: x, y: 0, width: 1, height: 512))
                    for y in stride(from: (x * 13) % 46, to: 512, by: 48) {
                        cg.fill(.init(x: x, y: y, width: 13, height: 1))
                    }
                }
            }
            for i in 0..<(water ? 470 : 1_400) {
                let x = CGFloat.random(in: 0...512, using: &rng), y = CGFloat.random(in: 0...512, using: &rng)
                let color = i.isMultiple(of: 4) ? palette.background : palette.fringe
                cg.setStrokeColor(pigment(color, alpha: water ? 0.26 : 0.30).cgColor)
                cg.setLineCap(.round)
                cg.setLineWidth(water ? 0.47 : 0.75)
                cg.move(to: .init(x: x, y: y))
                cg.addQuadCurve(to: .init(x: x + (water ? 3.4 : 1.1), y: y - (water ? 0.0 : 2)),
                                control: .init(x: x + 0.9, y: y - 0.65))
                cg.strokePath()
            }
        }
    }

    private func dirt(_ root: SCNNode, track: TrailTrack, palette: HabitatPalette, woodland: Bool) {
        let curve = track.centerline
        let width = track.width
        var vertices: [SCNVector3] = []
        var order: [UInt32] = []
        var edges: [CGPoint] = []
        var length: Float = 0
        for (i, point) in curve.enumerated() {
            let a = curve[max(0,i-1)], b = curve[min(i+1,curve.count-1)]
            let forward = simd_normalize(b - a)
            let side = SIMD2(-forward.y,forward.x)
            let distance = Float(min(i,curve.count-1-i))
            let taper = min(1, 0.48 + distance * 0.28)
            let radius = width * ((woodland ? 0.65 : 0.51) + sin(Float(i)*0.23)*0.064) * taper
            let left = point - side * radius, right = point + side * radius
            vertices += [.init(left.x,0.014,left.y), .init(right.x,0.014,right.y)]
            if i > 0 { length += simd_distance(curve[i-1],point) }
            edges += [CGPoint(x:0,y:CGFloat(length*0.28)),CGPoint(x:1,y:CGFloat(length*0.28))]
            if i > 0 {
                let k = UInt32(i * 2)
                order += [k-2,k-1,k,k-1,k+1,k]
            }
        }
        let normals = [SCNVector3](repeating: .init(0,1,0), count: vertices.count)
        let coordinates = vertices.map {
            CGPoint(x:CGFloat(($0.x+18)*0.037),y:CGFloat(($0.z+18)*0.037))
        }
        let mesh = SCNGeometry(sources:[.init(vertices:vertices),.init(normals:normals),.init(textureCoordinates:coordinates),
                                       .init(textureCoordinates:edges)],
                               elements:[.init(indices:order,primitiveType:.triangles)])
        let dirt = node(mesh,palette.path,on:root)
        let coating = material(palette.path).copy() as? SCNMaterial
        if woodland {
            coating?.diffuse.contents = Self.pathPigment
            coating?.transparent.contents = Self.pathEdge
            coating?.transparent.mappingChannel = 1
            coating?.transparent.wrapT = .repeat
            coating?.transparencyMode = .aOne
            coating?.writesToDepthBuffer = false
            coating?.diffuse.contentsTransform = SCNMatrix4MakeScale(5.2,5.2,1)
        } else {
            coating?.diffuse.contents = trailTexture(palette,water:false,top:palette.path)
        }
        coating?.diffuse.wrapS = .repeat
        coating?.diffuse.wrapT = .repeat
        coating?.diffuse.mipFilter = .linear
        coating?.isDoubleSided = true
        dirt.geometry?.firstMaterial = coating
        dirt.castsShadow = false
    }

    private func scatter(_ root: SCNNode, area: TrailArea, map: TrailMap, palette: HabitatPalette, habitat: Habitat?,
                         clearance: TrailRockClearance, rng: inout TrailRandom) {
        let tracks = map.tracks(in: area)
        for i in 0..<(area.id == 0 ? 116 : 83) {
            let angle = Float.random(in: -.pi...Float.pi, using: &rng)
            let r = sqrt(Float.random(in: 0.06...0.95, using: &rng))
            let x = cos(angle) * area.radius.x * r, z = sin(angle) * area.radius.y * r
            let point = TrailPoint(x,z)
            guard abs(x) > 2.8 || abs(z) > 12,
                  !map.crossings.contains(where: { crossing in
                      let p = point + area.center
                      let t = crossing.lineProgress(p)
                      return (-0.5...1.35).contains(t) && simd_distance(crossing.point(at: t), p) < 2.6
                  }),
                  !map.wildlife.contains(where: { simd_distance($0.position, point + area.center) < 1.7 })
            else { continue }
            let size = Float.random(in: 0.24...0.68, using: &rng)
            let world = area.center + point
            if i.isMultiple(of: 9) && habitat != .apartment && habitat != .yacht {
                guard clearance.fits(at: world, radius: size * 2.16) else { continue }
                rock(root, i.isMultiple(of: 2) ? palette.cliff : palette.fringe, x, 0.16, z,
                     size * 1.6, size * 0.74, size * 1.1, turn: angle)
            } else if [.space, .rift].contains(where: { $0 == habitat }) {
                if i.isMultiple(of: 4) { crystal(root, palette.flora[i % 3], x, 0, z, size * 1.65, lean: sin(angle) * 0.37) }
                else if clearance.fits(at: world, radius: size * 1.16) {
                    rock(root, palette.cliff, x, 0.015, z, size * 0.86, size * 0.21, size * 0.62)
                }
            } else if habitat == .apartment || (habitat == .yacht && area.id == 1) {
                if i.isMultiple(of: 8) { planters(root, x: x, z: z, flora: palette.flora) }
            } else if habitat == nil || [.forest,.cave,.yurt].contains(where: { $0 == habitat }) {
                guard tracks.allSatisfy({ $0.distance(to: point) > $0.width * 0.5 + size }) else { continue }
                paintedPlant("WoodlandFern", on: root, x: x, z: z, height: size * 1.7, width: size * 3.3,
                             mirror: i.isMultiple(of: 2))
            } else {
                let leaf: UInt32 = i.isMultiple(of: 5) ? palette.flora[i % 3] : palette.fringe
                for blade in -1...1 {
                    let plant = oval(root, leaf, x + Float(blade) * size * 0.28, size * 0.25, z,
                                     size * 0.12, size * 0.59, size * 0.14)
                    plant.eulerAngles.z = Float(blade) * 0.53
                }
                if i.isMultiple(of: 4) {
                    flower(root, x, z, color: palette.flora[i % 3], size: size * 0.72)
                } else if i.isMultiple(of: 13) && habitat == .cave {
                    mushroom(root, palette.flora[i % 3], x, z, size * 1.6)
                }
            }
        }
    }

    private func districtGrove(_ root: SCNNode, area: TrailArea,palette: HabitatPalette,habitat: Habitat?,
                               tracks: [TrailTrack],rng: inout TrailRandom) {
        for i in 0..<42 {
            let angle = Float.random(in: -.pi ... .pi,using:&rng)
            let r = Float.random(in:0.34...0.95,using:&rng)
            let p = TrailPoint(cos(angle),sin(angle))*area.radius*r
            let world = area.center+p
            let yard = world-TrailMap.ranchCenter, margin = TrailMap.pastureSize(RanchGame.maxPastureLevel)+[2,2]
            let inYard = abs(yard.x)<margin.x && abs(yard.y)<margin.y
            guard !inYard, tracks.allSatisfy({ $0.distance(to:p)>3.7 }) else { continue }
            let height = Float.random(in:3.1...6.9,using:&rng)
            switch habitat {
            case .forest,.yurt:
                paintedPlant("BellTree",on:root,x:p.x,z:p.y,height:height,width:height*0.93,mirror:i.isMultiple(of:2))
            case .cave,.dream:
                paintedPlant("GlowcapCluster",on:root,x:p.x,z:p.y,height:height*0.66,width:height*0.86,mirror:i.isMultiple(of:2))
            case .apartment:
                if i.isMultiple(of:4) { house(root,x:p.x,z:p.y,scale:1,height:height,wall:palette.fringe,roof:palette.cliff) }
            case .yacht:
                if i.isMultiple(of:3) { palm(root,p.x,p.y) }
            default:
                if i.isMultiple(of:2) { crystal(root,palette.flora[i%3],p.x,0,p.y,height,lean:0.14*sin(angle)) }
            }
        }
    }

    func pastureFence(level: Int) -> SCNNode {
        let rails = SCNNode()
        let r = TrailMap.pastureSize(level)
        func side(_ a: TrailPoint,_ b: TrailPoint) {
            let count = max(1,Int(ceil(simd_distance(a,b)/2.6)))
            for i in 0...count {
                let p = a+(b-a)*Float(i)/Float(count)
                box(rails,0x936F65,p.x,0.54,p.y,0.22,1.14,0.23,bevel:0.035)
            }
            for y: Float in [0.36,0.82] { beam(rails,0xBB9980,[a.x,y,a.y],[b.x,y,b.y],0.072) }
        }
        for x in [-r.x,r.x] { side([x,-r.y],[x,r.y]) }
        for z in [-r.y,r.y] { side([-r.x,z],[-2.5,z]); side([2.5,z],[r.x,z]) }
        let node = rails.flattenedClone()
        node.simdPosition = [TrailMap.ranchCenter.x,0,TrailMap.ranchCenter.y]
        return node
    }

    private func bridge(_ crossing: TrailCrossing, cost: Int, palette: HabitatPalette, habitat: Habitat?) -> (deck: SCNNode, gate: SCNNode) {
        let deck = SCNNode()
        let gate = SCNNode()
        gate.name = "gate:\(crossing.area)"
        let direction = crossing.direction
        let turn = atan2(direction.x, direction.y)
        let side = TrailPoint(direction.y,-direction.x)
        let length = simd_distance(crossing.start,crossing.end)
        let boards = max(2, Int(length / 0.53))
        let isStone = [.cave,.apartment,.space,.dream,.rift].contains { $0 == habitat }
        for i in 0...boards {
            let t = Float(i) / Float(boards)
            let position = crossing.point(at: t)
            let y = crossing.height(at: t)
            let colors: [UInt32] = isStone ? [palette.cliff, palette.path, palette.path] : [0xB88673, 0xD4A185, 0xDBAC87]
            let board = box(deck, colors[i % 3], position.x, y - 0.12, position.y,
                            CGFloat(crossing.width + 0.12), 0.28, CGFloat(length / Float(boards) + 0.019), bevel: 0.026)
            board.eulerAngles.y = turn
            if i.isMultiple(of: 4) {
                for sign: Float in [-1,1] {
                    let p = position + side * (crossing.width * 0.48) * sign
                    beam(deck, palette.cliff, [p.x,y-0.24,p.y],[p.x,y+0.58,p.y],0.081)
                    oval(deck, palette.accent, p.x, y+0.64, p.y, 0.101, 0.11, 0.101, glow: true)
                }
            }
        }
        for sign: Float in [-1,1] {
            let offset = side * (crossing.width * 0.48) * sign
            let a = crossing.start + offset, b = crossing.end + offset
            beam(deck, palette.cliff, [a.x,crossing.startHeight + 0.41,a.y],[b.x,crossing.endHeight + 0.41,b.y],0.053)
        }

        guard cost > 0 else { return (deck,gate) }
        let g = crossing.gate
        let height = crossing.height(at: crossing.gateAt)
        gate.position = .init(g.x,height,g.y)
        gate.eulerAngles.y = turn
        for sign: Float in [-1,1] {
            box(gate, palette.cliff, sign * 2.14, 0.84, 0, 0.40, 1.83, 0.46, bevel: 0.09)
            crystal(gate, palette.accent, sign * 2.14, 1.65, 0, 0.55)
        }
        for i in 0..<7 {
            let bar = box(gate, isStone ? 0xAE90BD : 0x815C67, Float(i-3) * 0.57, 0.73, 0, 0.22, 1.29, 0.22)
            bar.eulerAngles.z = i.isMultiple(of: 2) ? 0.07 : -0.07
        }
        box(gate, palette.cliff, 0, 1.30, 0.01, 4.23, 0.15, 0.29)
        box(gate, palette.cliff, 0, 0.45, 0.01, 4.23, 0.14, 0.29)
        let gem = hoop(gate, 0xFFE6AE, 0.23, 0.04, 0, 1.02, -0.22, glow: true)
        gem.eulerAngles.x = .pi / 2
        gatePrice(cost, on: gate)
        return (deck, gate)
    }

    func planetLandmark(_ habitat: Habitat, sealed: Bool) -> SCNNode {
        let group = SCNNode(), p = habitat.palette
        switch habitat {
        case .saltern, .tuft:
            var garden = PlanetGarden()
            garden.silhouette(habitat,height:4.5,variant:2,leaves:p.flora[0],flower:p.accent)
            group.addChildNode(paintedGarden(garden))
        case .cave:
            arch(group,x:0,z:0,scale:0.96,color:0x687F8C,accent:0xEBA4AC)
            mushroom(group,0xC680BC,-1.3,0.7,1.2)
            mushroom(group,0xE99A86,1.4,0.5,0.7)
        case .forest:
            prismGarden(group,0,0,p,height:3.1)
            prismGarden(group,-1.2,0.6,p,height:1.5)
        case .yurt: yurt(group,x:0,z:0,color:0xE6B069)
        case .apartment:
            house(group,x:0,z:0,scale:0.83,height:3.0,wall:0xECB898,roof:0xA85F76)
            house(group,x:-1.75,z:-0.6,scale:0.66,height:2.0,wall:0xE9D4A7,roof:0x688B89)
        case .yacht:
            palm(group,-0.9,0.5)
            palm(group,0.8,-0.6)
        case .space: antenna(group,0,0,color:p.accent)
        case .dream: ruins(group,x:0,z:0,palace:true,palette:p,foundationDepth:1.5)
        case .rift: seam(group,moving:group,x:0,z:0,palette:p,sealed:sealed)
        }
        return group.flattenedClone()
    }

    private func gatePrice(_ cost: Int, on gate: SCNNode) {
        let badge = SCNNode()
        badge.position.y = 2.12
        badge.constraints = [SCNBillboardConstraint()]
        gate.addChildNode(badge)

        let text = SCNText(string: "\(cost)", extrusionDepth: 0)
        text.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        text.flatness = 0.4
        let (low, high) = text.boundingBox
        let scale: Float = 0.024
        let iconSide: Float = 0.56
        let iconSpace = iconSide + 0.07
        let contentWidth = iconSpace + (high.x - low.x) * scale
        let backing = SCNPlane(width: CGFloat(contentWidth) + 0.38, height: 0.70)
        backing.cornerRadius = 0.17
        node(backing, 0x392C4B, on: badge, glow: true).castsShadow = false
        let spore = SCNPlane(width: CGFloat(iconSide), height: CGFloat(iconSide))
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIImage(named: RanchIcon.spores.assetName)
        material.writesToDepthBuffer = false
        spore.firstMaterial = material
        let emblem = SCNNode(geometry: spore)
        emblem.position = .init((iconSide - contentWidth) / 2, 0, 0.012)
        emblem.castsShadow = false
        badge.addChildNode(emblem)
        let ink = node(text, 0xFFE3A7,
                       at: .init(iconSpace - contentWidth / 2 - low.x * scale, -(low.y + high.y) * scale / 2, 0.011),
                       on: badge, glow: true)
        ink.scale = .init(scale,scale,scale)
        ink.castsShadow = false
    }

    private func trailTarget(_ name: String, on parent: SCNNode, build: (SCNNode) -> Void) {
        let target = SCNNode()
        build(target)
        let model = target.flattenedClone()
        model.name = name
        parent.addChildNode(model)
    }

    private func landmarks(_ root: SCNNode, moving: SCNNode, area: TrailArea, palette p: HabitatPalette,
                           habitat: Habitat?, clearance: TrailRockClearance, sealed: Bool) -> [TrailObstacle] {
        var blockers: [TrailObstacle] = []
        func block(_ x: Float, _ z: Float, _ size: Float) { blockers.append(.init(at: [x,z], radius: size)) }
        func rockSite(_ x: Float, _ z: Float, radius: Float) -> TrailPoint? {
            clearance.site(near: area.center + [x,z], radius: radius, in: area).map { $0 - area.center }
        }
        func garden(_ x: Float, _ z: Float, height: Float) {
            guard clearance.fits(at: area.center + [x,z], radius: 1.22) else { return }
            prismGarden(root, x,z,p,height:height)
        }
        if area.id >= 3 {
            switch area.id {
            case 3: arch(root,x:6,z:-9,scale:2.15,color:p.cliff,accent:p.accent)
            case 4:
                switch habitat {
                case .space,.rift: garden(-8,-6,height:5.2)
                case .yurt: windmill(root,moving:moving,x:-8,z:-6,palette:p)
                case .apartment: arch(root,x:-8,z:-6,scale:3.1,color:p.cliff,accent:p.accent)
                default: cascade(root,moving:moving,x:-8,z:-6,height:10,palette:p)
                }
            case 5:
                switch habitat {
                case .forest:
                    cascade(root,moving:moving,x:-8,z:-13,height:13,palette:p)
                    shadedTree(moving,p.flora[0],-12,-9,2.6,flowering:true)
                case .cave:
                    garden(-8,-11,height:7.2)
                    mushroom(root,p.flora[2],-4,-14,4.2)
                case .yurt:
                    peak(root,x:-10,y:0,z:-12,height:12,color:p.cliff,snow:0xE9E6E5)
                    block(-10,-12,4.5)
                case .space:
                    for x: Float in [-10,-5,0] { antenna(root,x,-11,color:p.accent) }
                    reactor(root,x:-5,z:-15,palette:p)
                case .yacht:
                    house(root,x:-5,z:-11,scale:1.35,height:7.4,wall:0xFFE4C5,roof:p.cliff)
                    trailLamp(root,-5,-10,p)
                    block(-5,-11,2)
                case .rift: seam(root,moving:moving,x:-5,z:-12,palette:p,sealed:true)
                default: ruins(root,x:-5,z:-10,palace:true,palette:p)
                }
            case 6: garden(-5,6,height:3.8)
            default: arch(root,x:-8,z:4,scale:2.7,color:p.cliff,accent:p.accent)
            }
            return blockers
        }
        switch habitat {
        case .saltern, .tuft:
            if let habitat {
                let landmark = planetLandmark(habitat,sealed:sealed)
                landmark.position = SCNVector3(-8,0,-6)
                root.addChildNode(landmark)
                block(-8,-6,0.8)
            }
        case nil:
            house(root, x: -6.7, z: -4.8, scale: 1.54, height: 3.3, wall: 0xEAB986, roof: 0x785D88)
            block(-6.7,-4.8,2.7)
            trailTarget("nursery", on: moving) { conservatory($0, x: 7.7, z: -4.2, palette: p) }
            block(7.7,-4.2,2.0)
            for (x,z): (Float,Float) in [(-9,3),(-10,5),(9,3),(8.5,6),(-6,-8),(4,-9)] {
                shadedTree(moving, p.flora[Int(abs(x+z)) % 3], x,z,1.39, flowering: x < 0)
                block(x,z,0.68)
            }
            for i in 0..<11 {
                let x = Float(i % 6) * 0.58 - 1.5
                let z = Float(i / 6) * 0.74 - 3.2
                oval(root, 0xB99477, x, -0.01, z, 0.43, 0.09, 0.29)
                flower(root, x,z,color: p.flora[i % 3],size: 0.44)
            }
            for x: Float in [-5.5,5.1] { trailLamp(root, x, 6.8, p) }
        case .cave:
            let pillars: [(Float,Float,Float)] = area.id == 0
                ? [(-13,-5,6.8),(-10,-13,5.8),(9,-12,7.2),(14,-6,5.9),(-13,6,3.7),(11,10,4.5)]
                : [(-10,-6,5.6),(0,-11,6.3),(10,-5,6.6),(8,9,3.7)]
            for (i, pillar) in pillars.enumerated() {
                let (originalX,originalZ,height) = pillar
                func footprint(_ size: Float) -> Float {
                    let primary = TrailRockClearance.footprint(size * 0.62, size * 0.73, size * 0.54)
                    let secondary = TrailRockClearance.footprint(size * 0.49, size * 0.51, size * 0.59) + 1.76
                    return max(primary,secondary)
                }
                let full = rockSite(originalX,originalZ,radius:footprint(height))
                let size = full == nil ? height * 0.69 : height
                guard let point = full ?? rockSite(originalX,originalZ,radius:footprint(size)) else { continue }
                let (x,z) = (point.x,point.y)
                let cover = coverPatch(on:moving,at:[x,z],height:size*0.32,radius:size*0.60)
                rock(cover, i.isMultiple(of: 2) ? 0x566782 : 0x685A83, 0, size * 0.26,0,
                     size * 0.62,size * 0.73,size * 0.54,turn:x)
                rock(cover, i.isMultiple(of: 3) ? 0x678789 : 0x72738E, 0.92,size*0.24,1.5,
                     size*0.49,size*0.51,size*0.59,turn:z)
                if i.isMultiple(of:2) { cliffVines(cover,spread:size*0.48,height:size*0.78,forward:size*0.49) }
                block(x,z,size * 0.34)
            }
            for (i, location) in [(-8.4,5.7),(-5.7,3.6),(6.0,6.7),(9.2,2.8),(8.6,-5.8),(-5.6,-6.7),(-3.8,-11.8)].enumerated() {
                let size: Float = i.isMultiple(of: 3) ? 3.4 : 2.4
                guard let point = rockSite(Float(location.0),Float(location.1),radius:max(1.2,size*0.66)) else { continue }
                let (x,z) = (point.x, point.y)
                let cover = coverPatch(on:moving,at:[x,z],height:size*0.79)
                paintedPlant("GlowcapCluster", on: cover, x: 0, z: 0, height: size * 1.12, width: size, mirror: i.isMultiple(of: 2))
                mushroom(root, p.flora[(i+1)%3], x+0.7,z+0.49,1.02)
                mushroom(root, p.flora[(i+2)%3], x-1.0,z+0.23,0.64)
                block(x,z,0.71)
            }
            if area.id == 0 {
                for x: Float in [-2.8,2.7] { trailLamp(root, x, 10.6, p) }
                for (x,z): (Float,Float) in [(-5,7),(4,8),(-8,-4),(7,-7),(3.8,2.8)] {
                    garden(x,z,height:1.86)
                }
                arch(root, x: 0, z: -10.4, scale: 1.5, color: 0x738B9F, accent: p.accent)
            } else if area.id == 1 {
                if let point = rockSite(1.9,-8.9,radius:5.0) {
                    cascade(root,moving:moving,x:point.x,z:point.y,height:8,palette:p)
                    block(point.x,point.y,2.0)
                }
            } else {
                ruins(root, x: 0, z: -6.4, palace: false, palette: p)
                block(0,-7.8,2.1)
            }
        case .forest:
            for (i, point) in [(-12,7),(-10,1),(-9,-6),(-3,-12),(4,-13),(9,-8),(13,-1),(11,6),(13,13),(-12,14)].enumerated() {
                let x = Float(point.0), z = Float(point.1)
                shadedTree(moving, p.flora[i%3], x,z, 1.32 + Float(i%4)*0.22, flowering: true)
                paintedPlant("WoodlandFern", on: root, x: x+0.75, z: z+0.57, height: 1.45, width: 2.7)
                if i.isMultiple(of: 2) { garden(x+1.4,z+0.96,height:1.41) }
                block(x,z,0.81)
            }
            if area.id == 0 { arch(root,x:0,z:-6.4,scale:1.35,color:0x917393,accent:p.accent) }
            if area.id == 1 {
                for x: Float in [-3.4,3.4] { shadedTree(moving,0xF4AC9C,x,-5.8,2.94, flowering: true); block(x,-5.8,1.32) }
                oval(root,0xFFE0A0,1,0.25,-4.2,1.47,0.30,0.79,glow:true)
            }
            if area.id == 2, let point = rockSite(0,-9.0,radius:5.0) {
                cascade(root,moving:moving,x:point.x,z:point.y,height:7.9,palette:p)
                block(point.x,point.y,2.7)
            }
        case .yurt:
            for (i, entry) in [(-10,-7),(-6,-9),(7,-10),(12,3),(-10,6)].enumerated() {
                let h = Float(i % 3) * 2.4 + 7.9
                guard let point = rockSite(Float(entry.0),Float(entry.1),radius:h*0.57) else { continue }
                peak(root,x:point.x,y:-0.4,z:point.y,height:h,color:0x887E9C,snow:0xF2E1DF)
                block(point.x,point.y,2.64)
            }
            if area.id == 0 || area.id == 1 {
                for (i, spot) in [(-5.5,3.8),(6.3,-4.8),(-3.6,-7.6)].enumerated() {
                    yurt(root, x: Float(spot.0),z:Float(spot.1), color: p.flora[i])
                    block(Float(spot.0),Float(spot.1),2.6)
                }
                windmill(root, moving: moving, x: 7.9,z: 2.4, palette: p)
                block(7.9,2.4,1.32)
            } else {
                ruins(root,x:0,z:-5.0,palace:false,palette:p)
                hoop(root, 0xFFEDB5, 1.9, 0.095, -3.9, 0.10, 1.8, glow: true)
            }
        case .apartment:
            if area.id == 2 {
                ruins(root,x:0,z:-7.8,palace:true,palette:p)
                block(0,-8.2,3.3)
            }
            for (i, point) in [(-9.2,-4.6),(8.2,-5.6),(-6.6,-10.5),(6.3,8.6)].enumerated() {
                let x = Float(point.0), z = Float(point.1)
                let height = Float(i+2)+1.0
                let cover = coverPatch(on:moving,at:[x,z],height:height*0.56)
                let facade = SCNNode()
                house(facade,x:0,z:0,scale:1.38,height:height,wall:i.isMultiple(of:2) ? 0xD49C9C : 0xABA0CE,roof:0x654676)
                cover.addChildNode(facade.flattenedClone())
                block(x,z,2.4)
            }
            for x: Float in [-5,5] {
                for z: Float in [-3,1,4.9] { planters(root,x:x,z:z,flora:p.flora) }
                trailLamp(root,x,6.8,p)
            }
        case .yacht:
            if area.id == 1 {
                ship(root, moving: moving, palette: p)
                block(0,-5.3,2.65)
                block(5.8,-4.2,1.42)
            } else {
                for (x,z): (Float,Float) in [(-8,5),(-9,-2),(-5.3,-8),(7,-7),(8.8,7.5)] {
                    palm(root, x,z)
                    block(x,z,0.58)
                }
                for i in 0..<7 {
                    let x = Float(i-3)*0.84 - 3.2
                    box(root, i.isMultiple(of: 2) ? 0xCC946C : 0xA57166, x,0.36,-5.1,0.67,0.7,0.63)
                }
                if area.id == 0 { house(root,x:7.8,z:-5,scale:1.51,height:3.2,wall:0xFFE1BA,roof:0xDA8086); block(7.8,-5,2.5) }
                else { arch(root,x:0,z:-6.5,scale:1.2,color:0xE6B58A,accent:0xB7FFDE) }
            }
        case .space:
            for (originalX,originalZ,h): (Float,Float,Float) in [(-8.5,-4.6,3.5),(9.2,-7.9,5.6),(-7.5,8,2.8),(9,5.2,3.8)] {
                guard let point = rockSite(originalX,originalZ,radius:TrailRockClearance.footprint(h,h*0.54,h*0.66)) else { continue }
                let (x,z) = (point.x,point.y)
                rock(root,p.cliff,x,h*0.18,z,h,h*0.54,h*0.66,turn:x)
                garden(x+1.9,z+0.73,height:1.8)
                block(x,z,h*0.59)
            }
            if area.id == 0 {
                conservatory(root,x:4.6,z:-6.7,palette:p); block(4.6,-6.7,2.5)
                let planet = oval(root,0xA99DD1,-20,8,-20,4.2,4.2,4.2)
                planet.castsShadow = false
                hoop(root,0xE1BFEA,5.38,0.13,-20,8,-20,glow:true).eulerAngles.z = 0.40
            } else if area.id == 1 {
                for x: Float in [-4,0,4] { antenna(root,x,-6.2,color:p.accent); block(x,-6.2,1.18) }
            } else {
                reactor(root,x:0,z:-7,palette:p); block(0,-7,2.6)
            }
        case .dream:
            for (x,z): (Float,Float) in [(-9,3),(-7,-7),(9,-6),(7.5,6.6)] {
                garden(x,z,height:2.30)
                mushroom(root,0xF3ADDB,x+0.91,z+0.76,1.83)
            }
            if area.id == 2 {
                trailTarget("story", on: moving) { ruins($0,x:0,z:-8,palace:true,palette:p) }
                block(0,-9,3.2)
                for i in 0..<8 {
                    let a = Float(i) * 0.78
                    let x = cos(a)*6, z = sin(a)*4 - 0.4
                    crystal(root,i.isMultiple(of:2) ? 0xEEBAFF : 0xC3A9FA,x,0,z,1.87)
                    hoop(root,0xFFF1C6,0.52,0.047,x,0.96,z,glow:true)
                }
            } else { arch(root,x:0,z:-5.8,scale:1.47,color:0xAC91CB,accent:0xFFF0C4) }
        case .rift:
            for i in 0..<9 {
                let a = Float(i) * 0.71
                guard let point = rockSite(cos(a)*9.6,sin(a)*8.15,radius:2.49) else { continue }
                let (x,z) = (point.x,point.y)
                rock(root,p.cliff,x,0.48,z,1.8,1.33,1.35,turn:a)
                crystal(root,p.flora[i%3],x,0.9,z,2.0,lean:sin(a)*0.35)
                block(x,z,0.98)
            }
            if area.id == 2 {
                trailTarget("story", on: moving) { seam($0,moving:moving,x:0,z:-6,palette:p,sealed:sealed) }
            } else {
                seam(root,moving:moving,x:0,z:-6,palette:p,sealed:true)
            }
            block(0,-7.2,1.5)
        }
        return blockers
    }
}

extension RanchArt {
    private func coverPatch(on root: SCNNode, at point: TrailPoint, height: Float, radius: Float? = nil) -> SCNNode {
        let model = SCNNode()
        model.name = "trail-cover"
        model.position = .init(point.x,0,point.y)
        let center = SCNNode()
        center.name = "cover-center"
        center.position.y = height
        center.scale.x = radius ?? max(1.14, height*0.54)
        model.addChildNode(center)
        root.addChildNode(model)
        return model
    }

    private func shadedTree(_ root: SCNNode, _ tint: UInt32, _ x: Float, _ z: Float, _ size: Float, flowering: Bool = false) {
        let model = coverPatch(on:root,at:[x,z],height:size*(flowering ? 1.77 : 2.18),
                               radius:flowering ? size*1.93 : nil)
        if flowering {
            paintedPlant("BellTree", on: model, x: 0, z: 0, height: size * 3.65,
                         width: size * 3.60, mirror: sin(x+z) > 0, foliage: tint)
            return
        }
        let canopy = SCNNode()
        tree(canopy,tint,0,0,size)
        model.addChildNode(canopy.flattenedClone())
    }

    private func cliffVines(_ root: SCNNode, spread: Float, height: Float, forward: Float) {
        for index in 0..<3 {
            let start = (Float(index)-1)*spread*0.63
            let reach = height * (0.55+Float(index%2)*0.24)
            var points: [SIMD3<Float>] = []
            var radii: [Float] = []
            for i in 0..<11 {
                let t=Float(i)/10, turn = t*7.2+Float(index)*1.39
                let sway = sin(turn)*spread*0.17
                let p = SIMD3<Float>(start+sway,height-reach*t,forward*(0.69+0.31*sin(t*2.02)))
                points.append(p)
                radii.append((1-t*0.78)*0.061)
                if i > 1 {
                    let side: Float = i.isMultiple(of:2) ? 1 : -1
                    let leaf = oval(root,i.isMultiple(of:3) ? 0x82BA98 : 0x579B88,p.x+side*0.098,p.y-0.07,p.z+0.019,0.17,0.079,0.044)
                    leaf.eulerAngles = .init(0,0.12*side,-0.65*side)
                }
            }
            tendril(root,0x558E83,points:points,radii:radii)
        }
    }

    private func flower(_ root: SCNNode, _ x: Float, _ z: Float, color: UInt32, size: Float) {
        let y = size * 0.83
        beam(root,0x5C936F,[x,0,z],[x,y,z],CGFloat(size*0.075))
        for i in 0..<5 {
            let a = Float(i) * 1.25664
            oval(root,color,x+cos(a)*size*0.20,y,z+sin(a)*size*0.20,size*0.22,size*0.09,size*0.19)
        }
        oval(root,0xFFE793,x,y+size*0.048,z,size*0.19,size*0.09,size*0.19,glow:true)
    }

    private func trailLamp(_ root: SCNNode, _ x: Float, _ z: Float, _ p: HabitatPalette) {
        box(root,p.cliff,x,0.1,z,0.55,0.22,0.53)
        beam(root,0x6B5D79,[x,0.12,z],[x,1.23,z],0.072)
        oval(root,0xFFE2A8,x,1.24,z,0.19,0.26,0.19,glow:true)
        node(SCNCone(topRadius:0.018,bottomRadius:0.26,height:0.26),p.cliff,at:.init(x,1.54,z),on:root)
    }

    private func sign(_ root: SCNNode, x: Float, z: Float, tint: UInt32) {
        for side: Float in [-1,1] { beam(root,0x6F566C,[x+side*0.31,0,z],[x+side*0.31,0.94,z],0.063) }
        box(root,0x805D70,x,0.93,z,0.96,0.68,0.13,bevel:0.085)
        box(root,0xEAC4A1,x,0.94,z+0.071,0.77,0.47,0.035,bevel:0.03)
        for i in 0..<3 {
            box(root,0x9A7687,x-0.048+Float(i%2)*0.042,1.05-Float(i)*0.08,z+0.093,0.39,0.018,0.016,bevel:0.006)
        }
        oval(root,tint,x+0.37,1.27,z,0.074,0.085,0.074,glow:true)
    }

    private func prismGarden(_ root: SCNNode, _ x: Float, _ z: Float, _ p: HabitatPalette, height: Float) {
        rock(root,p.cliff,x,0.09,z,0.86,0.24,0.69,turn:0.09)
        for (i, offset): (Int, [Float]) in [(0,[0,0]),(1,[-0.5,0.24]),(2,[0.52,-0.22]),(3,[0.28,0.46])] {
            crystal(root,i == 0 ? p.accent : p.flora[i%3],x+offset[0],0.12,z+offset[1],
                    height * (i == 0 ? 1 : 0.42 + Float(i)*0.08),lean:offset[0]*0.75)
        }
    }

    private func arch(_ root: SCNNode, x: Float, z: Float, scale: Float, color: UInt32, accent: UInt32) {
        var stone = PlanetGarden()
        let warm = blendPigments(color,0xCFAB91,0.37)
        let moss = blendPigments(0x8CB172,color,0.28)
        for sign: Float in [-1,1] {
            stone.anchor = [x+sign*2.28*scale,-0.17*scale,z]
            stone.frame = simd_quatf(angle:sign*0.35,axis:[0,1,0])
            stone.scale = scale
            stone.ledgestone([0.91,1.68,0.85],tone:color)
            stone.anchor += [-sign*0.19*scale,1.27*scale,-0.06*scale]
            stone.ledgestone([0.84,1.25,0.81],tone:warm)
        }
        stone.anchor = [x-0.04*scale,2.30*scale,z-0.08*scale]
        stone.frame = simd_quatf(angle:-0.05,axis:[0,0,1])
        stone.rings(.zero,[2.38,0.83,0.91],[(0.78,0,warm),(0.96,0.08,color),(1,0.46,warm),
                    (0.94,0.56,color),(0.94,0.74,moss),(0.76,0.90,moss),(0.01,0.98,moss)],sides:14,rough:0.09)
        node(stone.mesh.geometry(),0xFFFFFF,on:root)
        let ivy = SCNNode()
        ivy.position = .init(x+scale*1.70,0,z)
        root.addChildNode(ivy)
        cliffVines(ivy,spread:scale*0.83,height:scale*2.2,forward:scale*0.83)
        crystal(root,accent,x-scale*2.58,0,z+0.53,scale*0.63,lean:-0.30)
        crystal(root,accent,x+scale*2.58,0,z+0.53,scale*0.55,lean:0.24)
    }

    private func cascade(_ root: SCNNode, moving: SCNNode, x: Float, z: Float, height: Float, palette: HabitatPalette) {
        for i in 0..<6 {
            let dx = Float(i % 3 - 1)*2.19, dy = height * (i < 3 ? 0.28 : 0.68)
            rock(root,palette.cliff,x+dx,dy,z-1.0,1.7,height*0.48,1.38,turn:dx)
        }
        let pool = oval(root,0x79CFDC,x,0.045,z+2.43,3.75,0.073,2.42,gloss:true)
        pool.geometry?.firstMaterial = streamMaterial(0x61BBCD,flowing:false)
        pool.castsShadow = false
        fallsSheet(moving,tint:0x9EDCE8,at:[x,0.06,z+0.80],width:2.86,height:height*1.01)
        fallsSheet(moving,tint:0x68C7DA,at:[x+1.58,0.06,z+0.53],width:0.80,height:height*0.91)
        for i in 0..<8 {
            let f = Float(i)
            let fleck = oval(moving,0xDCF9F1,x+sin(f*2.4)*1.04,height*f/8,z+1.33-f*0.078,
                             0.078,0.41,0.062,glow:true)
            fleck.castsShadow = false
            let drop = SCNAction.moveBy(x:0,y:-CGFloat(height),z:0.68,duration:1.2)
            let reset = SCNAction.moveBy(x:0,y:CGFloat(height),z:-0.68,duration:0)
            fleck.runAction(.repeatForever(.sequence([.wait(duration:Double(i)*0.04),drop,reset])))
        }
        for i in 0..<9 {
            let a = Float(i)*2.399
            oval(root,0xE1FBEA,x+sin(a)*1.32,0.17,z+1.75+cos(a)*0.80,0.45,0.13,0.32,glow:true)
        }
        for xOffset: Float in [-2.72,2.6] { prismGarden(root,x+xOffset,z+1.8,palette,height:1.63) }
    }

    private func house(_ root: SCNNode, x: Float, z: Float, scale: Float, height: Float, wall: UInt32, roof: UInt32) {
        let w = 3.0 * scale, d = 2.85 * scale
        box(root,wall,x,height/2,z,CGFloat(w),CGFloat(height),CGFloat(d),bevel:0.17)
        let top = SCNPyramid(width:CGFloat(w*1.16),height:CGFloat(scale*1.10),length:CGFloat(d*1.16))
        node(top,roof,at:.init(x,height,z),on:root)
        box(root,0x62506D,x+w*0.31,height+0.38,z-0.47,CGFloat(scale*0.38),0.98,CGFloat(scale*0.40))
        for i in 0..<Int(max(1,height/1.48)) {
            for side: Float in [-1,1] {
                let cx = x + side * w * 0.27, y = Float(i)*1.39 + 1.08
                box(root,roof,cx,y,z+d*0.50,0.79,0.91,0.12)
                box(root,i.isMultiple(of:2) ? 0xFFC88E : 0xF1B19E,cx,y,z+d*0.50+0.088,0.56,0.68,0.06,bevel:0.047)
                box(root,roof,cx,y,z+d*0.50+0.128,0.055,0.67,0.036,bevel:0.012)
            }
        }
        box(root,roof,x,0.62,z+d*0.50+0.052,0.82,1.33,0.12)
        oval(root,0xFFE59B,x+0.24,0.60,z+d*0.50+0.127,0.058,0.059,0.045)
    }

    private func yurt(_ root: SCNNode, x: Float, z: Float, color: UInt32) {
        node(SCNCylinder(radius:2.13,height:1.85),0xF1D8B6,at:.init(x,0.9,z),on:root)
        node(SCNCone(topRadius:0.11,bottomRadius:2.32,height:1.3),color,at:.init(x,2.42,z),on:root)
        hoop(root,0xE19D7A,2.13,0.061,x,1.61,z)
        hoop(root,0xDFAB7B,2.13,0.053,x,0.46,z)
        box(root,0x68536F,x,0.70,z+2.12,0.91,1.45,0.14)
        for i in 0..<9 {
            let a = Float(i)*0.698
            let px=x+cos(a)*2.10, pz=z+sin(a)*2.10
            beam(root,0xBE8C79,[px,0,pz],[px,1.63,pz],0.039)
        }
    }

    private func peak(_ root: SCNNode, x: Float, y: Float, z: Float, height: Float, color: UInt32, snow: UInt32) {
        let top = SCNCone(topRadius:0.10,bottomRadius:CGFloat(height*0.53),height:CGFloat(height))
        top.radialSegmentCount = 7
        let mountain = node(top,color,at:.init(x,y+height/2,z),on:root)
        mountain.eulerAngles.z = 0.08
        let cap = SCNCone(topRadius:0.06,bottomRadius:CGFloat(height*0.187),height:CGFloat(height*0.35))
        cap.radialSegmentCount = 7
        let snowcap = node(cap,snow,at:.init(x-height*0.027,y+height*0.817,z),on:root)
        snowcap.eulerAngles.z = mountain.eulerAngles.z
    }

    private func windmill(_ root: SCNNode, moving: SCNNode, x: Float, z: Float, palette: HabitatPalette) {
        let stand = SCNCone(topRadius:0.68,bottomRadius:1.17,height:3.9)
        node(stand,0xE7C3A2,at:.init(x,1.9,z),on:root)
        node(SCNCone(topRadius:0.03,bottomRadius:0.88,height:0.87),palette.cliff,at:.init(x,4.16,z),on:root)
        let wheel = SCNNode()
        wheel.position = .init(x,2.96,z+0.78)
        moving.addChildNode(wheel)
        oval(wheel,0x86617A,0,0,0,0.21,0.21,0.24)
        for i in 0..<4 {
            let wing = SCNNode()
            wing.eulerAngles.z = Float(i) * Float.pi / 2 + 0.47
            wheel.addChildNode(wing)
            box(wing,0x815F74,0,0.83,0,0.094,1.66,0.16)
            box(wing,0xFFF0CA,0.19,0.96,0.022,0.43,1.18,0.09,bevel:0.04)
        }
        wheel.runAction(.repeatForever(.rotateBy(x:0,y:0,z:2 * .pi,duration:16)))
    }

    private func palm(_ root: SCNNode, _ x: Float, _ z: Float) {
        beam(root,0xB38476,[x,0,z],[x+0.32,1.72,z-0.10],0.14)
        beam(root,0xC89478,[x+0.32,1.64,z-0.10],[x+0.75,3.19,z],0.11)
        for i in 0..<7 {
            let a = Float(i)*0.897
            let leaf = oval(root,i.isMultiple(of:2) ? 0x7FC89E : 0x86D4A2,
                            x+0.75+cos(a)*0.85,3.20,z+sin(a)*0.85,1.12,0.13,0.27)
            leaf.eulerAngles = .init(0,-a,cos(a)*0.17)
        }
    }

    private func planters(_ root: SCNNode, x: Float, z: Float, flora: [UInt32]) {
        box(root,0x997E86,x,0.15,z,1.17,0.35,0.73)
        box(root,0x765D72,x,0.32,z,1.03,0.07,0.58)
        for i in 0..<3 {
            flower(root,x+Float(i-1)*0.31,z+Float(i%2)*0.13,color:flora[i],size:0.33+Float(i%2)*0.11)
        }
    }

    private func conservatory(_ root: SCNNode, x: Float, z: Float, palette: HabitatPalette) {
        let dome = oval(root,0xA5E1E2,x,1.21,z,2.31,1.85,1.91,gloss:true)
        dome.opacity = 0.75
        node(SCNCylinder(radius:2.32,height:0.46),0xE6DFC9,at:.init(x,0.21,z),on:root)
        for i in 0..<3 {
            let ring = hoop(root,palette.accent,1.98,0.05,x,1.10,z,glow:true)
            ring.eulerAngles = .init(Float.pi/2,Float(i)*1.05,0)
            ring.scale = .init(1.08,0.96,0.85)
        }
        box(root,0x8F9CB1,x,0.61,z+1.78,1.21,1.29,0.65,bevel:0.18)
    }

    private func antenna(_ root: SCNNode, _ x: Float, _ z: Float, color: UInt32) {
        node(SCNCylinder(radius:0.81,height:0.36),0x817BA7,at:.init(x,0.16,z),on:root)
        beam(root,0xD0CCEB,[x,0.31,z],[x,2.24,z],0.12)
        let dish = oval(root,0xA1A0CB,x,2.18,z,1.10,0.18,0.80)
        dish.eulerAngles.x = 0.29
        beam(root,0xB8C4EB,[x,2.16,z],[x+0.1,2.96,z+0.24],0.065)
        oval(root,color,x+0.1,2.97,z+0.24,0.19,0.19,0.19,glow:true)
    }

    private func reactor(_ root: SCNNode, x: Float, z: Float, palette: HabitatPalette) {
        node(SCNCylinder(radius:2.38,height:0.72),0x9F91A8,at:.init(x,0.33,z),on:root)
        crystal(root,0xCDF797,x,0.58,z,3.85,lean:0.1)
        for i in 0..<3 { hoop(root,palette.accent,1.75-CGFloat(i)*0.23,0.075,x,0.90+Float(i)*0.77,z,glow:true) }
        for i in 0..<5 {
            let a = Float(i)*1.2566
            let px = x+cos(a)*2.06, pz = z+sin(a)*2.06
            beam(root,0xD2C8E7,[px,0.53,pz],[px,1.81,pz],0.10)
        }
    }

    private func ruins(_ root: SCNNode, x: Float, z: Float, palace: Bool, palette: HabitatPalette, foundationDepth: Float = 0) {
        let stone: UInt32 = palace ? 0xD9BFD7 : 0x8994AD
        let top: UInt32 = palace ? 0xA77EA8 : palette.cliff
        let h: Float = palace ? 6.8 : 3.75
        for side: Float in [-1,1] {
            let px = x + side * 3.75
            node(SCNCylinder(radius:palace ? 1.32 : 0.91,height:CGFloat(h+foundationDepth)),stone,at:.init(px,(h-foundationDepth)/2,z),on:root)
            if palace {
                node(SCNCone(topRadius:0.04,bottomRadius:1.55,height:2.06),top,at:.init(px,h+1.02,z),on:root)
                crystal(root,palette.accent,px,h+2,z,0.61)
            } else {
                box(root,top,px,h,z,2.05,0.32,1.89)
            }
            for i in 0..<(palace ? 3 : 2) {
                oval(root,palette.accent,px,Float(i)*1.45+1.64,z+(palace ? 1.32 : 0.91),0.21,0.41,0.047,glow:true)
            }
        }
        let wallTop = h*0.97, wallBottom = foundationDepth > 0 ? -foundationDepth : h*0.25
        box(root,stone,x,(wallTop+wallBottom)/2,z,6.83,CGFloat(wallTop-wallBottom),1.20)
        box(root,0x534260,x,1.24-foundationDepth/2,z+0.63,2.45,CGFloat(2.49+foundationDepth),0.18,bevel:0.16)
        let keystone = oval(root,palette.accent,x,2.83,z+0.66,0.39,0.27,0.09,glow:true)
        keystone.eulerAngles.z = 0.25
        for i in 0..<7 { box(root,stone,x+Float(i-3)*0.83,h+0.12,z,0.58,0.57,1.17) }
    }

    private func ship(_ root: SCNNode, moving: SCNNode, palette: HabitatPalette) {
        box(root,0xF2E1C9,0,1.12,-5.3,6.5,2.36,4.46,bevel:0.38)
        box(root,0xAD617D,0,2.32,-5.3,6.95,0.37,4.74,bevel:0.18)
        for x: Float in [-2.35,-0.79,0.79,2.35] {
            box(root,0x7FBBC8,x,1.34,-3.04,0.89,0.91,0.13,bevel:0.10)
        }
        for (x,z,h): (Float,Float,Float) in [(-4.8,-4,8.2),(5.8,-4.2,6.45)] {
            beam(root,0x966F76,[x,0,z],[x,h,z],0.14)
            beam(root,0x966F76,[x-0.15,h-0.66,z],[x+3.28,h-0.66,z],0.068)
            let canvas = UIBezierPath()
            canvas.move(to:.init(x:0.20,y:0.24))
            canvas.addQuadCurve(to:.init(x:0.21,y:CGFloat(h*0.74)),controlPoint:.init(x:1.07,y:CGFloat(h*0.37)))
            canvas.addQuadCurve(to:.init(x:3.48,y:0.39),controlPoint:.init(x:3.51,y:CGFloat(h*0.47)))
            canvas.close()
            let sail = node(SCNShape(path:canvas,extrusionDepth:0.076),0xFFF0D0,at:.init(x,h*0.15,z),on:root)
            sail.eulerAngles.y = -0.35
            let flag = box(moving,0xF28F9C,x+0.49,h-0.06,z,1.04,0.37,0.065)
            flag.runAction(.repeatForever(.sequence([.rotateBy(x:0,y:0.23,z:0.11,duration:0.7),.rotateBy(x:0,y:-0.23,z:-0.11,duration:0.7)])))
        }
        for x: Float in [-7.1,7.2] {
            hoop(root,0xFFC99C,0.48,0.11,x,0.75,1.66).eulerAngles.x = .pi/2
        }
    }

    private func seam(_ root: SCNNode, moving: SCNNode, x: Float, z: Float, palette: HabitatPalette, sealed: Bool) {
        let color: UInt32 = sealed ? 0xA3E9D7 : 0xFFA0D9
        let halo = hoop(root,color,2.79,0.091,x,3.17,z,glow:true)
        halo.eulerAngles.x = .pi/2
        halo.scale = .init(0.81,1,1.20)
        oval(root,0x4B3767,x,3.23,z-0.38,2.32,3.12,0.21,glow:true)
        let points: [SIMD3<Float>] = [[x-0.78,5.61,z],[x-0.10,4.79,z],[x+0.59,3.64,z],
                                       [x-0.38,2.90,z],[x+0.19,1.67,z],[x-0.07,0.88,z]]
        for (a,b) in zip(points,points.dropFirst()) {
            beam(moving,color,a,b,sealed ? 0.032 : 0.13).geometry?.firstMaterial = material(color,glow:true)
        }
        for offset: Float in [-2.9,2.9] { crystal(root,palette.accent,x+offset,0,z,2.11,lean:offset*0.11) }
    }
}
