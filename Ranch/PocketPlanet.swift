import SceneKit
import simd

extension PlanetSurface {
    static func place(_ node: SCNNode, at p: TrailPoint, height: Float, yaw: Float = 0) {
        node.simdPosition = point(p,height)
        node.simdOrientation = frame(p) * simd_quatf(angle:yaw,axis:[0,1,0])
    }
}

extension Habitat {
    var planetColors: (grass: UInt32, leaf: UInt32, ocean: UInt32, blossom: UInt32) {
        switch self {
        case .cave: (0xA2C960,0x52985B,0x347D90,0xE7719C)
        case .forest: (0xCA7452,0xA76B55,0xB86544,0xE4B78C)
        case .yurt: (0x668A69,0x437C78,0x375A66,0xC797D3)
        case .apartment: (0xE7BB69,0x69905A,0xDCAF61,0xF5D088)
        case .yacht: (0x674F51,0x67515F,0xEF6838,0xE89553)
        case .space: (0x87935B,0x536C50,0x436D62,0xBE91B2)
        case .dream: (0xC2ADD7,0x8A88B7,0x838CC3,0xF4BDD5)
        case .saltern: (0xF2ECE2,0xBE2E47,0x87B5CD,0xE94A5E)
        case .tuft: (0xF3B7C9,0xBD86BF,0xA4C8CC,0xF7BD80)
        case .rift: (0x77528D,0x6251AC,0x78C9DA,0xA6D4F8)
        }
    }
}

struct PlanetGarden {
    var mesh = ScenicMesh(painted:true)
    var footing = PlanetFooting()
    var distantFoliage = false
    var frame = simd_quatf(angle:0,axis:[0,1,0])
    var anchor = SIMD3<Float>.zero
    var scale: Float = 1

    mutating func move(to p: TrailPoint, height: Float, turn: Float = 0) {
        anchor = PlanetSurface.point(p,height)
        frame = PlanetSurface.frame(p) * simd_quatf(angle:turn,axis:[0,1,0])
        scale = PlanetSurface.scale(at:p)
    }

    // Rounded, slightly faceted forms share one vertex-colored draw per region.
    mutating func bulb(_ center: SIMD3<Float>, _ size: SIMD3<Float>, _ tone: UInt32,
                       sides: Int = 8, rings: Int = 5, taper: Float = 0, lean: Float = 0) {
        let first = UInt32(mesh.vertices.count)
        for j in 0...rings {
            let v = Float(j)/Float(rings)
            let a = (v-0.5) * .pi
            let h = sin(a), w = max(0.002,cos(a))*(1-taper*h)
            let color = blendPigments(tone,h > 0 ? 0xFFF0B2 : 0x244968,abs(h)*(h > 0 ? 0.13 : 0.23))
            for i in 0...sides {
                let b = Float(i % sides)*2 * .pi/Float(sides)
                let direction = SIMD3<Float>(cos(b)*w,h,sin(b)*w)
                let at = center + size*direction + SIMD3<Float>(lean*v,0,0)
                let n = simd_normalize(SIMD3<Float>(cos(b)*cos(a),h,sin(b)*cos(a))/size)
                mesh.vertex(anchor + frame.act(at*scale),normal:frame.act(n),u:0,v:0,color:color)
                if i < sides && j < rings {
                    let k = first + UInt32(j*(sides+1)+i), row = UInt32(sides+1)
                    mesh.quad(k,k+row,k+1,k+row+1)
                }
            }
        }
    }

    mutating func cap(_ s: Float, tone: UInt32) {
        bulb([0,s*0.4,0],[s*0.13,s*0.5,s*0.13],0xF8DDB6)
        bulb([0,s*0.80,0],[s*0.53,s*0.29,s*0.47],tone,taper:-0.22)
        for i in 0..<4 {
            let a = Float(i)*1.57
            bulb([cos(a)*s*0.26,s*1.024,sin(a)*s*0.22],[s*0.09,s*0.027,s*0.07],0xFFF0CF,sides:6,rings:3)
        }
    }
}

extension RanchArt {
    func planetScenery(_ map: TrailMap, habitat: Habitat, sentries: [TrailPoint] = []) -> TrailScenery {
        let root = SCNNode(), tones = habitat.planetColors
        let hideaway = map.secretEntrance
        let ocean = SCNSphere(radius:CGFloat(PlanetSurface.radius-0.17))
        ocean.segmentCount = 112
        let sea = node(ocean,tones.ocean,on:root)
        sea.name = "ocean"
        ocean.firstMaterial = biomeSea(habitat,tone:tones.ocean)
        var gates: [Int:SCNNode] = [:]
        var cover: [SCNNode] = []
        var solid = [TrailObstacle(at:map.nursery,radius:0.96),TrailObstacle(at:map.dock,radius:0.78)]
        var stones: [TrailObstacle] = []
        let foliage = TrailFoliage()
        var treeModels: [Int:PlanetProp] = [:]
        var flowerModels: [Int:PlanetProp] = [:]
        let seed = Habitat.allCases.firstIndex(of:habitat) ?? 0
        var rng = TrailRandom(state:UInt64(941+seed*283))
        let areas = map.areas + map.outerIslets
        let landmarks = map.isletLandmarks(sentries:sentries)
        var landmarkModels: [Int:PlanetProp] = [:]
        if habitat.hasTidalShore { root.addChildNode(tidalShallows(areas,habitat:habitat)) }
        if habitat == .cave || habitat == .space { root.addChildNode(shoals(around:map.areas[0])) }
        let rock = habitat.shoreColors.rock
        let turf = blendPigments(tones.grass,tones.leaf,0.41)
        let coastRings: [(radius: Float, color: UInt32)] = [
            (1.009, tones.grass), (1.016, turf), (1.022, blendPigments(rock,0xB89879,0.43)),
            (1.032, rock), (1.036, blendPigments(rock,0xDAC9A6,0.33)),
            (1.044, blendPigments(rock,0x656F78,0.28)), (1.064, blendPigments(rock,tones.ocean,0.27)),
            (1.085, blendPigments(rock,tones.ocean,0.62))]
        let groundFinish = habitat == .tuft || habitat == .saltern ? textileOrSaltGround(habitat) : nil
        for area in areas {
            var land = ScenicMesh(painted:true)
            let crown = habitat == .rift && area.id == TrailMap.riftSummit
            let riftTrail = map.trailToRift(in: area)
            let sides = area.id == 0 ? 400 : crown ? 146 : 88
            let steps = area.id == 0 ? 72 : crown ? 50 : 25
            let lastRow = steps+coastRings.count
            for j in 0...lastRow {
                let r = min(1,Float(j)/Float(steps))
                for i in 0...sides {
                    let a = Float(i % sides)*2 * .pi/Float(sides)
                    let coast = area.shoreline(a)
                    let ring = j <= steps ? r : coastRings[j-steps-1].radius
                    let p = area.center + TrailPoint(cos(a),sin(a))*area.radius*(ring*coast)
                    var h = area.elevation(at:p)
                    let grain = 0.5+0.24*sin(p.x*1.15+p.y*0.68)+0.18*cos(p.y*0.94-p.x*0.43)
                    var c = habitat.groundInk(p,height:h,area:area,grain:grain)
                    if let riftTrail {
                        let edge = riftTrail.width * 0.5 + (grain - 0.5) * 0.4
                        let ink = max(0, min(1, (edge - riftTrail.distance(to: p - area.center)) * 1.8))
                        c = blendPigments(c, blendPigments(0x9787AD, 0xC8B8D3, grain), ink * 0.77)
                    }
                    if crown && map.riftRockFace(at: p) {
                        let veins = 0.50 + 0.5 * sin(h * 2.1 + p.x * 0.17)
                        c = blendPigments(c, blendPigments(0x463953, 0x88769B, veins), 0.58 + grain * 0.22)
                    }
                    if j > steps {
                        let strata = coastRings[j-steps-1].color
                        c = blendPigments(strata,rock,0.09+0.09*cos(a*9+Float(area.id)))
                        h = area.coastHeight(at:p,fraction:ring)
                    }
                    let normal = PlanetSurface.normal(p)
                    land.vertex(PlanetSurface.point(p,h), normal:normal,u:p.x,v:p.y,color:c)
                    if j < lastRow && i < sides {
                        let k = UInt32(j*(sides+1)+i), row = UInt32(sides+1)
                        land.quad(k,k+1,k+row,k+row+1)
                    }
                }
            }
            let row = sides+1
            for j in 1..<lastRow {
                for i in 0...sides {
                    let k = j*row+i
                    let along = SIMD3<Float>(land.vertices[j*row+(i+1)%sides])-SIMD3<Float>(land.vertices[j*row+(i+sides-1)%sides])
                    let radial = SIMD3<Float>(land.vertices[k+row])-SIMD3<Float>(land.vertices[k-row])
                    let n = simd_cross(along,radial)
                    if simd_length_squared(n)>1e-12 { land.normals[k] = SCNVector3(simd_normalize(n)) }
                }
            }
            let ground = node(land.geometry(),0xFFFFFF,on:root)
            if habitat == .rift {
                let ink = material(0xFFFFFF).copy() as! SCNMaterial
                ink.shaderModifiers = [.surface:"""
                    #pragma body
                    float2 p = _surface.diffuseTexcoord;
                    float grain = fract(sin(dot(floor(p*27.0),float2(12.98,78.23)))*43758.54);
                    float fleck = smoothstep(0.978,0.999,grain)*(1.0-smoothstep(0.12,0.47,length(fract(p*27.0)-0.5)));
                    _surface.diffuse.rgb *= 0.92+0.13*grain;
                    _surface.emission.rgb += float3(0.11,0.20,0.25)*fleck;
                    """]
                ground.geometry?.firstMaterial = ink
            }
            if let groundFinish {
                ground.geometry?.firstMaterial = groundFinish
            }
            ground.name = "land:\(area.center.y)"
            var garden = PlanetGarden()
            if habitat == .space || habitat == .saltern { root.addChildNode(marshPool(area)) }
            if habitat == .rift && [0,1,2,4].contains(area.id) {
                if !crown { root.addChildNode(dreamCurrent(area)) }
                root.addChildNode(dreamDust(area))
            }
            let near = area.id == 0
            let paths = map.crossings.filter { $0.area == area.id || $0.fromArea == area.id }
            let playable = area.id < map.areas.count
            let feature = landmarks.first { $0.area == area.id }
            if let feature {
                let variant = (area.id+1)%3
                let model: PlanetProp
                if let cached = landmarkModels[variant] {
                    model = cached
                } else {
                    var art = PlanetGarden()
                    art.isletLandmark(habitat,variant:variant)
                    model = planetProp(art)
                    landmarkModels[variant] = model
                }
                let (low,high) = model.geometry.boundingBox
                let radius = hypot(max(abs(low.x),high.x),max(abs(low.z),high.z))
                let height = min(2.50,1.38+0.20*simd_reduce_min(area.surfaceRadii))
                let size = min(height/high.y,feature.radius/radius)
                let p = feature.point, metric = PlanetSurface.metric(at:p,height:area.elevation(at:p))
                let node = model.placed(at:p,on:area,scale:size,yaw:0.23+0.16*Float(area.id%3),inset:0.025)
                node.name = "islet-landmark:\(area.id)"
                root.addChildNode(node)
                cover.append(node)
                solid.append(.init(at:p,radius:radius*size,metric:metric))
            }
            let scatterCount = near ? 255 : max(6,Int((82*area.sceneryFraction).rounded()))
            let localNests = map.wildlife.filter { $0.area == area.id }
            for i in 0..<scatterCount {
                let t = Float.random(in:0..<6.283,using:&rng)
                let r = sqrt(Float.random(in:0...0.97,using:&rng))
                let p = area.center + TrailPoint(cos(t),sin(t))*area.radius*(r*area.shoreline(t))
                if map.onRiftCrown(p) || map.onRiftApproach(p) { continue }
                if crown && map.riftRockFace(at: p) {
                    let breadth: Float = 0.80 + 1.2 * abs(sin(t * 11))
                    garden.move(to: p, height: area.elevation(at: p) - 0.24, turn: t)
                    garden.ledgestone([breadth, 0.75 + abs(cos(t * 8)) * 1.35, breadth * 0.73],
                                      tone: i.isMultiple(of: 3) ? 0x71617E : 0x493D60, planted: false)
                    continue
                }
                if let hideaway, hideaway.needsClearGround(at:p) { continue }
                let yard = map.inPasture(p,level:RanchGame.maxPastureLevel,inset:-0.9)
                let metric = PlanetSurface.metric(at:p,height:area.height)
                if landmarks.contains(where:{ simd_length(($0.point-p)*metric) < $0.radius+0.70 }) { continue }
                let lane = paths.contains { crossing in
                    let end = crossing.area == area.id ? crossing.end : crossing.start
                    let axis = (end-area.center)*metric, delta = (p-area.center)*metric
                    let f = max(0,min(1,simd_dot(delta,axis)/max(0.01,simd_length_squared(axis))))
                    return simd_length(delta-axis*f) < crossing.width*0.5+0.40
                } || (abs(p.x)<1.65 && near) || (riftTrail.map { $0.distance(to: p - area.center) < $0.width * 0.58 } ?? false)
                garden.move(to:p,height:area.elevation(at:p)-0.015,turn:t)
                let size = Float.random(in:0.72...1.4,using:&rng)
                let water = area.creek(at:p.x)
                let alongRiver = abs(p.y-water.center)
                if area.hasCreek && alongRiver < water.width+0.4 { continue }
                if (habitat == .space || habitat == .saltern) && area.poolFraction(at:p)<1 { continue }
                let oasis = area.hasCreek && abs(p.x+7)<5.6 && alongRiver < water.width+3.2
                if habitat == .yacht && i%4 == 0 && i%12 != 0 && !yard { continue }
                if habitat == .apartment && !oasis && (!playable || i%7 != 0) { continue }
                if !yard && !lane && (i%4 == 0 || habitat == .apartment && oasis && i%3 == 0) && (habitat != .apartment || oasis) {
                    let color = [tones.leaf,blendPigments(tones.leaf,habitat == .dream ? 0xD9A0CB : 0xA6C75F,0.57),
                                 blendPigments(tones.leaf,habitat == .dream ? 0x8385B8 : 0x307B69,0.39)][i%3]
                    let bush = i%16 == 0
                    let height = (habitat == .rift ? 1.46 : 1)*size*(bush ? 1.65 : (i%12 == 0 ? 6.8 : 4.7))*(habitat == .yurt ? 1.25 : 1)*(0.26+0.74*area.reliefScale)
                    if !bush {
                        if feature != nil { continue }
                        let chartScale = PlanetSurface.scale(at:p)
                        let trunk = height*0.105/(playable ? chartScale*chartScale : chartScale)
                        if playable && (localNests.contains(where:{ simd_length(($0.position-p)*metric) < 1.15+height*0.38 }) ||
                            solid.contains(where:{ $0.blocks(p,clearance:trunk+0.75) })) { continue }
                        if let hideaway, hideaway.blocksThreshold(at:p,radius:trunk) { continue }
                        let type = playable ? (i%7 == 0 ? 2 : (i/4)%2) : (i/4)%3
                        let key = type*3+i%3
                        if treeModels[key] == nil {
                            var tree = PlanetGarden()
                            tree.silhouette(habitat,height:1,variant:type,leaves:color,flower:tones.blossom)
                            let model = planetProp(tree)
                            if [.cave,.dream,.space].contains(habitat) {
                                var distant = PlanetGarden(distantFoliage:true)
                                distant.silhouette(habitat,height:1,variant:type,leaves:color,flower:tones.blossom)
                                model.geometry.levelsOfDetail = [SCNLevelOfDetail(geometry:paintedGarden(distant).geometry,worldSpaceDistance:34)]
                            }
                            treeModels[key] = model
                        }
                        let n = treeModels[key]!.placed(at:p,on:area,scale:playable ? height : height*chartScale,yaw:t)
                        root.addChildNode(n)
                        cover.append(n)
                        solid.append(.init(at:p,radius:trunk))
                    } else if habitat == .forest {
                        if playable { garden.scale = size }
                        garden.reefDebris(5+i%3,on:area,at:p)
                    } else if playable {
                        let variant = 5+i%3
                        if flowerModels[variant] == nil {
                            var shrub = PlanetGarden()
                            if habitat.hasDistinctTerrain { shrub.undergrowth(habitat,variant:variant,flower:tones.blossom,leafColor:color) }
                            else { shrub.shrub(color,berries:tones.blossom,fruiting:variant != 6) }
                            flowerModels[variant] = planetProp(shrub)
                        }
                        let n = flowerModels[variant]!.placed(at:p,on:area,scale:size,yaw:t)
                        foliage.add(n,at:p,yaw:t)
                    } else if habitat.hasDistinctTerrain {
                        garden.undergrowth(habitat,variant:5+i%3,flower:tones.blossom,leafColor:color)
                    } else {
                        garden.shrub(color,berries:tones.blossom,fruiting:i%3 != 1)
                    }
                } else if playable && (i%6 == 2 || i%3 == 0 || (!yard && !lane && i%9 == 1)) {
                    let type = !yard && !lane && i%9 == 1 ? 4 : (i%6 == 2 ? 3 : i%5%3)
                    if habitat == .forest {
                        garden.scale = size*max(0.65,garden.scale)
                        garden.reefDebris(type,on:area,at:p)
                        continue
                    }
                    if flowerModels[type] == nil {
                        var herb = PlanetGarden()
                        herb.undergrowth(habitat,variant:type,flower:tones.blossom,leafColor:blendPigments(tones.leaf,0x80B94D,0.5))
                        flowerModels[type] = planetProp(herb)
                    }
                    let n = flowerModels[type]!.placed(at:p,on:area,scale:size*max(0.65,garden.scale),yaw:t,inset:0.015)
                    foliage.add(n,at:p,yaw:t)
                } else if playable && i%11 == 5 {
                    guard !lane && !localNests.contains(where:{ simd_length(($0.position-p)*metric) < 1.25 }) else { continue }
                    let radius = size*0.56
                    guard garden.seatRock(on:area,at:p,radius:radius*1.21) else { continue }
                    garden.ledgestone([radius,size*0.39,radius*0.84],tone:rock,planted:true)
                    stones.append(.init(at:p,radius:radius))
                } else if i%3 == 0 && !habitat.hasDistinctTerrain { garden.flowers(tones.blossom,size)
                } else if !yard && !lane {
                    if habitat.hasTidalShore {
                        garden.tussock(size,tone:blendPigments(tones.grass,tones.leaf,0.40))
                    } else if garden.seatRock(on:area,at:p,radius:size*0.46) {
                        garden.ledgestone([size*0.38,size*0.18,size*0.29],tone:rock,planted:true)
                    }
                }
            }
            if habitat == .tuft && playable {
                for i in 0..<(near ? 1250 : Int(235*area.sceneryFraction)) {
                    let a = Float.random(in:0..<6.283,using:&rng)
                    let r = sqrt(Float.random(in:0...0.97,using:&rng))
                    let point = area.center + area.radius*TrailPoint(cos(a),sin(a))*(r*area.shoreline(a))
                    let h = area.elevation(at:point)
                    garden.move(to:point,height:h-0.025,turn:0.72*sin(point.x*0.29)+0.32*cos(point.y*0.41))
                    let tone = habitat.groundInk(point,height:h,area:area,grain:0.5)
                    garden.pileTuft(tone,length:0.15+0.11*sin(Float(i)*2.4))
                }
            }
            if habitat.hasTidalShore { garden.tideRocks(area,crossings:map.crossings) }
            if near && (habitat == .cave || habitat == .dream) {
                for j in 0..<32 {
                    let z = Float(j)*0.68-3.3
                    let side: Float = j%3 == 0 ? -1 : 1
                    let x = 0.39*sin((z-area.creek(at:0).center)*0.58)+side*(0.74+0.24*sin(z*2.0))
                    let p = TrailPoint(x,z)
                    let creek = area.creek(at:x)
                    guard abs(z-creek.center)>creek.width+0.85 else { continue }
                    garden.move(to:p,height:area.elevation(at:p)+0.014,turn:Float(j)*2.4)
                    let size = 0.094+0.054*cos(z)
                    garden.ledgestone([size*1.4,0.047,size],tone:j%3 == 0 ? 0xB29D7F : 0xD9C49B)
                }
            }
            let plants = paintedGarden(garden)
            garden.footing.fit(to:plants,on:area,seatOnSlope:false)
            root.addChildNode(plants)
        }
        if habitat == .forest {
            var fossil = PlanetGarden()
            fossil.ammonite()
            fossil.rings([0,-0.06,0],[0.35,0.18,0.14],[(1,0,0xA67D62),(0.92,0.72,0xB48B69),(0.58,1,0xC09471),(0.01,1,0xC09471)],sides:12,planted:true)
            let shell = planetProp(fossil)
            let clear = TrailRockClearance(map:map)
            for (id,offset,h): (Int,TrailPoint,Float) in [
                (0,[2.6,-1.3],2.95),(0,[-8.1,-2.7],2.05),(1,[3.8,1.4],3.35),(3,[-3.4,2.2],2.5)] {
                let radius = h*0.49
                guard let area = map.areas.first(where:{ $0.id == id }),
                      let p = clear.site(near:area.center+offset,radius:radius,in:area),
                      !solid.contains(where:{ $0.blocks(p,clearance:radius) }) else { continue }
                let n = shell.placed(at:p,on:area,scale:h,yaw:0.28+offset.x*0.035,inset:0.18)
                root.addChildNode(n)
                cover.append(n)
                solid.append(.init(at:p,radius:radius))
            }
        }
        if habitat == .apartment {
            let sand = map.areas[0]
            var palm = PlanetGarden()
            palm.palm()
            let model = planetProp(palm)
            for (x,bank,h): (Float,Float,Float) in [(-8.9,1.0,4.5),(-6.8,1.0,5.8),(-5.1,-1.0,4.7),(-9.8,-1.0,3.7),(-4.7,1.0,3.5)] {
                let channel = sand.creek(at:x)
                let p = TrailPoint(x,channel.center+bank*(channel.width+0.48))
                guard !solid.contains(where:{ $0.blocks(p,clearance:0.49) }) else { continue }
                let node = model.placed(at:p,on:sand,scale:h,yaw:x)
                root.addChildNode(node)
                cover.append(node)
                solid.append(.init(at:p,radius:0.44))
            }
        }
        if habitat == .cave {
            let clearing = map.areas[0]
            var bell = PlanetGarden(), daisy = PlanetGarden()
            bell.flowers(0x8781D3,1.36,form:2)
            daisy.flowers(0xFFF6D5,1.18)
            let models = [paintedGarden(bell).geometry,paintedGarden(daisy).geometry]
            for (patch,center) in [TrailPoint(-6.5,4.1),[6.8,5.0],[-7.9,-4.8],[3.8,-5.1]].enumerated() {
                for j in 0..<8 {
                    let angle = Float(j)*2.4, r = sqrt(Float(j))*0.40
                    let p = center+[r*cos(angle),r*sin(angle)]
                    let water = clearing.creek(at:p.x)
                    guard abs(p.y-water.center)>water.width+0.18 else { continue }
                    let node = SCNNode(geometry:models[(j+patch)%3 == 0 ? 1 : 0])
                    PlanetSurface.place(node,at:p,height:clearing.elevation(at:p),yaw:angle)
                    foliage.add(node,at:p,yaw:angle)
                }
            }
        }
        foliage.mount(on:root)
        if map.areas[0].hasCreek {
            root.addChildNode(planetCreek(map.areas[0],color:habitat == .apartment ? 0x479EAA : tones.ocean))
        }
        let featurePoint = map.areas[0].center + (habitat == .rift ? TrailPoint(-10.2, -5.6) : [-5.0,-4.3])
        let feature: SCNNode
        if habitat.hasDistinctTerrain {
            var hero = PlanetGarden()
            let height: Float = habitat == .rift ? 10.4 : habitat == .yacht ? 8.2 : 6.8
            if habitat == .apartment {
                hero.rings(.zero,[2.2,1.4,1.5],[(1,0,0xC18448),(0.8,0.5,0xD9A665),(0.62,0.74,0xBA8C57),(0.58,0.9,0xE5BA79),(0.01,1,0xEEC98B)],sides:9,planted:true)
            } else { hero.silhouette(habitat,height:height,variant:2,leaves:tones.leaf,flower:tones.blossom) }
            feature = planetProp(hero).placed(at:featurePoint,on:map.areas[0],scale:1,yaw:0.26)
        } else {
            feature = planetLandmark(habitat,sealed:false)
            PlanetSurface.place(feature,at:featurePoint,height:map.areas[0].elevation(at:featurePoint),yaw:0.26)
        }
        root.addChildNode(feature)
        if habitat == .yacht { feature.addChildNode(calderaVent(height:8.2)) }
        if habitat.hasDistinctTerrain {
            cover.append(feature)
        }
        func footprint(_ x: Float,_ z: Float,_ radius: Float) {
            let offset = TrailPoint(cos(0.26)*x+sin(0.26)*z,cos(0.26)*z-sin(0.26)*x)
            solid.append(.init(at:featurePoint+offset,radius:radius))
        }
        switch habitat {
        case .cave: footprint(-2.20,0,0.81); footprint(2.20,0,0.81)
        case .forest: footprint(0,0,0.78)
        case .yurt: footprint(0,0,0.89)
        case .apartment: footprint(0,0,1.9)
        case .yacht: footprint(0,0,5.35)
        case .saltern: footprint(0,0,0.65)
        case .tuft: footprint(0,0,1.12)
        case .space: footprint(0,0,0.64)
        case .dream:
            for x: Float in [-3.75,-2,-1,0,1,2,3.75] { footprint(x,0,abs(x)>3 ? 1.32 : 0.62) }
        case .rift: break
        }

        for crossing in map.crossings {
            let count = max(3,Int(ceil(crossing.length/0.42)))
            var planks = ScenicMesh()
            let side = crossing.width*0.5
            if !crossing.fungus {
                for i in 0..<count {
                    let t0 = Float(i)/Float(count), t1 = Float(i+1)/Float(count)
                    let k = UInt32(planks.vertices.count)
                    let deckTones: (UInt32,UInt32)
                    switch habitat {
                    case .forest: deckTones = (0xAA7158,0xDCA77E)
                    case .apartment: deckTones = (0xCB9959,0xEAC386)
                    case .yacht: deckTones = (0x605260,0x847584)
                    case .space: deckTones = (0x706E51,0xA29369)
                    case .rift where crossing.area == TrailMap.riftSummit: deckTones = (0x74658F,0xA799C4)
                    default: deckTones = (0xD8AA71,0xEFCA8B)
                    }
                    let c = i%3 == 0 ? deckTones.0 : deckTones.1
                    for (t,edge) in [(t0,side),(t0,-side),(t1,side),(t1,-side)] {
                        let up = crossing.normal(at:t,offset:edge)
                        planks.vertex(up*(PlanetSurface.radius+crossing.height(at:t)+0.025),normal:up,u:0,v:0,color:c)
                    }
                    planks.quad(k,k+2,k+1,k+3)
                    for (t,edge) in [(t0,side),(t0,-side),(t1,side),(t1,-side)] {
                        let up = crossing.normal(at:t,offset:edge)
                        planks.vertex(up*(PlanetSurface.radius+crossing.height(at:t)-0.16),normal:up,u:0,v:0,color:0x9B724F)
                    }
                    planks.quad(k,k+4,k+2,k+6)
                    planks.quad(k+1,k+3,k+5,k+7)
                    planks.quad(k,k+1,k+4,k+5)
                }
            }
            let deck: SCNNode
            if crossing.fungus {
                deck = shelfcapBridge(crossing)
                root.addChildNode(deck)
            } else { deck = node(planks.geometry(),0xFFFFFF,on:root) }
            deck.name = "bridge:\(crossing.area)"
            if map.areas[crossing.area].cost > 0 {
                let gate = SCNNode(); gate.name = "gate:\(crossing.area)"
                gate.simdScale.x = crossing.width/2.55
                for side: Float in [-1,1] { box(gate,0x876551,side*1.08,0.55,0,0.21,1.14,0.24) }
                box(gate,0xD69B63,0,0.68,0,2.24,0.22,0.15)
                oval(gate,0xFFDB82,0,0.72,0.12,0.18,0.18,0.09)
                PlanetSurface.place(gate,at:crossing.gate,height:crossing.height(at:crossing.gateAt),yaw:crossing.yaw(at:crossing.gateAt))
                gates[crossing.area] = gate; root.addChildNode(gate)
            }
        }
        func landmark(_ model: SCNNode,_ tag: String,_ p: TrailPoint,_ yaw: Float = 0) {
            model.name = tag
            PlanetSurface.place(model,at:p,height:map.area(at:p).elevation(at:p),yaw:yaw)
            root.addChildNode(model)
        }
        for area in map.areas {
            guard area.sceneryFraction > 0.28 else { continue }
            let p = area.id == 0 ? TrailMap.ranchCenter+[0.26,-6.0] : area.center+[0.65,1.45]
            if map.onRiftCrown(p) || map.onRiftApproach(p) { continue }
            var stone = PlanetGarden()
            stone.move(to:p,height:area.elevation(at:p))
            guard stone.seatRock(on:area,at:p,radius:0.62) else { continue }
            stone.ledgestone([0.51,0.32,0.44],tone:rock,planted:true)
            let boulder = paintedGarden(stone)
            stone.footing.fit(to:boulder,on:area,seatOnSlope:false)
            root.addChildNode(boulder)
            stones.append(.init(at:p,radius:0.51))
        }
        let cottage = nurseryCottage(habitat)
        landmark(cottage,"nursery",map.nursery)
        if let hideaway {
            landmark(concealedEntrance(habitat),"hideaway",hideaway.point,hideaway.yaw)
            solid.append(.init(at:hideaway.back,radius:0.68/simd_reduce_max(hideaway.metric)))
        }
        for mark in map.markers {
            let sign = SCNNode()
            box(sign,0x99684F,0,0.48,0,0.18,1,0.19)
            box(sign,0xEFC689,0,0.91,0,0.88,0.47,0.15)
            oval(sign,tones.leaf,0,0.94,0.095,0.14,0.11,0.035)
            landmark(sign,"note:\(mark.id)",mark.at)
        }
        if habitat == .rift {
            landmark(riftPortalModel(), "rift-portal", map.riftPortal)
        }
        let coveredNests = map.wildlife.filter { $0.behavior == .canopy }
        if !coveredNests.isEmpty {
            let template = nestCover(habitat)
            for (index,nest) in coveredNests.enumerated() {
                let shelter = template.node.clone()
                let area = map.areas[nest.area]
                let size = 0.48+0.52*area.reliefScale
                shelter.simdScale = .init(repeating:size)
                let base = area.canopyBase(for:nest)
                landmark(shelter,"canopy:\(nest.id)",base,Float(index%5-2)*0.19)
                template.footing.fit(to:shelter,on:area)
                cover.append(shelter)
                solid.append(.init(at:base,radius:0.36))
            }
        }
        return TrailScenery(root:root,gates:gates,obstacles:solid,cover:cover,lowStones:stones,foliage:foliage)
    }

    private func nestCover(_ habitat: Habitat) -> (node: SCNNode, footing: PlanetFooting) {
        let tones = habitat.planetColors
        var plant = PlanetGarden()
        switch habitat {
        case .yurt, .apartment, .space:
            plant.scale = habitat == .yurt ? 2.2 : habitat == .apartment ? 1.75 : 1.55
            plant.undergrowth(habitat,variant:habitat == .yurt ? 1 : 0,flower:tones.blossom,leafColor:tones.leaf)
        case .dream:
            plant.scale = 1.5
            plant.shrub(tones.leaf,berries:tones.blossom,fruiting:true)
        case .yacht:
            plant.scale = 1.3
            plant.basalt(true)
        case .rift:
            plant.scale = 2.2
            plant.obsidian(1)
        default:
            plant.silhouette(habitat,height:habitat == .forest ? 3.15 : 3.8,variant:2,leaves:tones.leaf,flower:tones.blossom)
        }
        let shelter = paintedGarden(plant)
        if habitat == .yacht || habitat == .rift {
            var fragments = PlanetGarden()
            fragments.anchor = [0.04,0.015,0.68]
            for i in 0..<3 {
                let color: UInt32 = habitat == .rift ? [0x8E83BC,0xA995CA,0x67628B][i] : [0x76595C,0x9C7370,0x60535C][i]
                let x = Float(i-1)*0.25
                fragments.bulb([x,0.12,0.10*cos(Float(i)*3)],[0.21,0.20-abs(x)*0.27,0.22],color,sides:5,rings:3,lean:0.08)
            }
            let rubble = paintedGarden(fragments)
            rubble.name = "loose-rubble"
            shelter.addChildNode(rubble)
        }
        return (shelter,plant.footing)
    }

    private func planetCreek(_ area: TrailArea, color: UInt32) -> SCNNode {
        let stream = SCNNode()
        var mesh = ScenicMesh(), lilies = PlanetGarden()
        let columns = 300, rows = 20
        var nearOutlet = Array(repeating:false,count:columns+1)
        func sample(_ x: Float, _ across: Float) -> TrailPoint {
            let channel = area.creek(at:x)
            let coast = area.coastFraction(at:[x,channel.center])
            let fan = min(1,max(0,(coast-1)/0.11))
            return [x,channel.center+across*channel.width*(1+0.78*fan)]
        }
        // Each side of the channel meets the curved coast at a different longitude.
        func end(_ side: Float, _ across: Float) -> Float {
            if area.habitat == .apartment { return area.center.x + side*area.radius.x*(side < 0 ? 0.80 : 0.74) }
            var low: Float = 0, high = area.radius.x*1.6
            for _ in 0..<18 {
                let middle = (low+high)/2
                if area.coastFraction(at:sample(area.center.x+side*middle,across)) < 1.12 { low = middle }
                else { high = middle }
            }
            return area.center.x + side*(low+high)/2
        }
        let edges = (0...rows).map { j -> (Float,Float) in
            let v = Float(j)*2/Float(rows)-1
            return (end(-1,v),end(1,v))
        }
        for i in 0...columns {
            let t = Float(i)/Float(columns)
            for j in 0...rows {
                let v = Float(j)*2/Float(rows)-1
                let x = edges[j].0 + (edges[j].1-edges[j].0)*t
                let p = sample(x,v), coast = area.coastFraction(at:p)
                let h = area.creekSurface(at:p)
                let right = PlanetSurface.point(p+[0.035,0],area.creekSurface(at:p+[0.035,0]))
                let down = PlanetSurface.point(p+[0,0.035],area.creekSurface(at:p+[0,0.035]))
                let at = PlanetSurface.point(p,h)
                let tone = blendPigments(color,0xA1D9BB,abs(v)*abs(v)*0.88)
                mesh.vertex(at,normal:simd_normalize(simd_cross(down-at,right-at)),
                            u:0.5+coast*(x<area.center.x ? -1 : 1)/2.24,v:v*0.5+0.5,color:tone)
                if coast >= 0.975 { nearOutlet[i] = true }
            }
            if i%(area.habitat == .space ? 6 : 17) == 0 {
                let x = edges[rows/2].0 + (edges[rows/2].1-edges[rows/2].0)*t
                let p = sample(x,sin(x)*0.63)
                if abs(x)>1.3 && area.coastFraction(at:p)<0.87 && (area.habitat != .apartment || abs(x+7)<2.5) {
                    lilies.move(to:p,height:area.creekSurface(at:p)+0.019,turn:x)
                    let pad: Float = area.habitat == .space ? 1.8 : 1
                    lilies.lilyPad([0,0.015,0],radius:0.29*pad,tone:0x80B87A,bloom:i%2 == 0)
                    lilies.lilyPad([0.28,0.014,0.26]*pad,radius:0.16*pad,tone:0xAAC984,bloom:false)
                    let bank = sample(x,i%2 == 0 ? 1.20 : -1.20)
                    lilies.move(to:bank,height:area.elevation(at:bank),turn:x)
                    lilies.rushes(size:0.81+0.22*cos(x),tone:0x7F9D64)
                }
            }
        }
        // Only the outlets blend into the sea. Inland water draws with the solid terrain.
        var outletIndices: [UInt32] = []
        for i in 0..<columns {
            for j in 0..<rows {
                let a = UInt32(i*(rows+1)+j), b = a+1, c = a+UInt32(rows+1), d = c+1
                if nearOutlet[i] || nearOutlet[i+1] { outletIndices += [a,b,c,c,b,d] }
                else { mesh.quad(a,b,c,d) }
            }
        }
        let water = SCNMaterial()
        water.lightingModel = .blinn
        water.isDoubleSided = true
        water.blendMode = .replace
        water.diffuse.contents = pigment(0xC3EADE)
        water.specular.contents = pigment(0xB2DED8)
        water.shininess = 0.43
        water.emission.contents = pigment(color)
        water.emission.intensity = 0.045
        water.specular.intensity = 0.18
        water.shaderModifiers = [.surface: """
            #pragma body
            float d = abs(_surface.diffuseTexcoord.x-0.5)*2.24;
            float v = _surface.diffuseTexcoord.y * 2.0 - 1.0;
            float time = scn_frame.time * \(UIAccessibility.isReduceMotionEnabled ? "0.0" : "1.0");
            float fall = smoothstep(0.969,0.999,d) * (1.0-smoothstep(1.031,1.057,d));
            float fan = smoothstep(1.018,1.048,d);
            float rivulet = sin(19.0*v+1.6*sin(55.0*d-time*3.0));
            float current = sin(d*111.0-time*3.6+2.0*sin(v*7.0+d*13.0));
            float glints = smoothstep(0.64,0.97,current)*smoothstep(0.15,0.9,rivulet);
            float lace = smoothstep(0.05,0.88,rivulet)*fall;
            float wash = sin((d-1.032)*191.0+2.9*v*v-time*4.1);
            float foam = 0.15*glints + fall*(0.25+0.48*lace)
                          + fan*smoothstep(0.60,0.97,wash)*(1.0-smoothstep(1.046,1.105,d))*0.63;
            float light = sin(d*101.0+1.3*sin(v*6.0-time*0.35)) + cos(v*14.0+1.5*cos(d*55.0-time*0.38));
            float caustic = (1.0-smoothstep(0.04,0.25,abs(light-0.22))) * smoothstep(0.15,0.91,abs(v));
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb,float3(0.80,0.98,0.94),clamp(foam+0.23*caustic,0.0,0.9));
            """]
        let channel = mesh.geometry()
        channel.firstMaterial = water
        let surface = SCNNode(geometry:channel)
        surface.name = "creek"
        surface.castsShadow = false
        stream.addChildNode(surface)
        if !outletIndices.isEmpty {
            let outlet = SCNGeometry(sources:channel.sources,elements:[.init(indices:outletIndices,primitiveType:.triangles)])
            let fade = water.copy() as! SCNMaterial
            fade.transparent.contents = Self.outletMask
            fade.transparencyMode = .aOne
            fade.blendMode = .alpha
            fade.writesToDepthBuffer = false
            outlet.firstMaterial = fade
            let mouth = SCNNode(geometry:outlet)
            mouth.name = "creek"
            mouth.castsShadow = false
            mouth.renderingOrder = 1
            stream.addChildNode(mouth)
        }
        stream.addChildNode(paintedGarden(lilies))
        for sign: Float in (area.habitat == .apartment ? [] : [-1,1]) {
            var low: Float = 0, high = area.radius.x*1.6
            for _ in 0..<16 {
                let middle = (low+high)*0.5
                if area.coastFraction(at:sample(area.center.x+sign*middle,0)) < 1.043 { low = middle }
                else { high = middle }
            }
            let x = area.center.x + sign*(low+high)*0.5
            let foot = sample(x,0)
            let direction = simd_normalize(sample(x+sign*0.18,0)-foot)
            let beside = TrailPoint(-direction.y,direction.x)
            var foam = ScenicMesh()
            for lane in 0..<3 {
                let base = UInt32(foam.vertices.count)
                for j in 0...36 {
                    let v = Float(j)/18-1
                    let width = area.creek(at:x).width*(1.06+0.18*Float(lane))
                    let wave = 0.15 + Float(lane)*0.39 + (1-v*v)*0.47
                    let thin = 0.06*(1-v*v)*(1-Float(lane)*0.15)
                    for edge: Float in [-1,1] {
                        let p = foot+beside*(v*width)+direction*(wave+edge*thin)
                        let up = PlanetSurface.frame(p).act([0,1,0])
                        foam.vertex(PlanetSurface.point(p,-0.143),normal:up,u:v,v:Float(lane)/3)
                    }
                    if j<36 { let k = base+UInt32(j*2); foam.quad(k,k+1,k+2,k+3) }
                }
            }
            let wash = SCNNode(geometry:foam.geometry())
            let ink = SCNMaterial()
            ink.lightingModel = .constant
            ink.diffuse.contents = pigment(0xB5EBE2)
            ink.transparency = 0.59
            ink.isDoubleSided = true
            ink.writesToDepthBuffer = false
            ink.shaderModifiers = [.fragment:"""
                #pragma transparent
                #pragma body
                float lane = _surface.diffuseTexcoord.y;
                float t = scn_frame.time * \(UIAccessibility.isReduceMotionEnabled ? "0.0" : "2.85");
                float pulse = 0.18+0.82*pow(0.5+0.5*cos(t-lane*6.283),2.0);
                _output.color *= pulse;
                """]
            wash.geometry?.firstMaterial = ink
            wash.renderingOrder = 2
            wash.castsShadow = false
            stream.addChildNode(wash)
        }
        for i in -5...5 {
            let p = TrailPoint(0,area.creek(at:0).center+Float(i)*0.395)
            let plank = box(stream,i%3 == 0 ? 0xCBA275 : 0xE2BB84,0,0,0,1.96,0.15,0.38,bevel:0.045)
            PlanetSurface.place(plank,at:p,height:area.meadowHeight(at:p)+0.04)
            plank.name = "ground"
        }
        var timber = PlanetGarden()
        for side: Float in [-1,1] {
            let x = side*0.87
            var tops: [SIMD3<Float>] = []
            for z: Float in [-1.94,0,1.94] {
                let p = TrailPoint(x,area.creek(at:0).center+z)
                let foot = PlanetSurface.point(p,area.meadowHeight(at:p)+0.05)
                let up = PlanetSurface.normal(p)
                let top = foot+up*(z == 0 ? 0.46 : 0.57)
                timber.branch(foot,top,0.074,0.059,0xA67951)
                let grain = top+up*0.027
                timber.branch(top,grain,0.061,0.050,0xE2BB83)
                tops.append(top-up*0.08)
            }
            for i in 1..<tops.count {
                let a = tops[i-1], b = tops[i]
                let sag = (a+b)/2 - simd_normalize(a+b)*0.14
                timber.branch(a,sag,0.028,0.028,0xB79667)
                timber.branch(sag,b,0.028,0.028,0xB79667)
            }
        }
        stream.addChildNode(paintedGarden(timber))
        return stream
    }

    private static let outletMask: UIImage = {
        let width = 512, height = 32
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size:CGSize(width:width,height:height),format:format).image { image in
            for j in 0..<height {
                let across = abs((CGFloat(j)+0.5)*2/CGFloat(height)-1)
                for i in 0..<width {
                    let coast = abs((CGFloat(i)+0.5)*2/CGFloat(width)-1)*1.12
                    let start = 1.016-0.037*across*across
                    let end = 1.104-0.049*across*across
                    let t = max(0,min(1,(coast-start)/(end-start)))
                    image.cgContext.setFillColor(UIColor(white:1,alpha:1-t*t*(3-2*t)).cgColor)
                    image.cgContext.fill(CGRect(x:i,y:j,width:1,height:1))
                }
            }
        }
    }()

    private func planetProp(_ garden: PlanetGarden) -> PlanetProp {
        let geometry = garden.mesh.geometry()
        geometry.firstMaterial = material(0xFFFFFF)
        return PlanetProp(geometry:geometry,footing:garden.footing)
    }

    func paintedGarden(_ garden: PlanetGarden) -> SCNNode {
        SCNNode(geometry:planetProp(garden).geometry)
    }

    private func nurseryCottage(_ habitat: Habitat) -> SCNNode {
        let house = SCNNode(), p = habitat.farmPalette
        box(house,p.wall,0,0.68,0,1.70,1.42,1.49,bevel:0.27)
        box(house,p.frame,0,0.45,0.72,0.56,0.9,0.15,bevel:0.18)
        oval(house,p.lamp,0.15,0.42,0.82,0.048,0.048,0.031)
        for x: Float in [-0.56,0.56] {
            box(house,p.roof,x,0.80,0.72,0.29,0.32,0.08,bevel:0.055)
            oval(house,p.trim,x,0.61,0.77,0.21,0.07,0.085)
        }
        oval(house,p.trim,0,1.13,0.76,0.19,0.16,0.06)
        oval(house,0xFFF0CC,0,1.17,0.80,0.12,0.16,0.06)
        let cottage = SCNNode()
        cottage.addChildNode(house.flattenedClone())
        cottage.addChildNode(farmRoof(habitat,width:2.17,depth:1.93,rise:0.97,at:[0,1.33,0]))
        return cottage
    }

    func planetFence(_ map: TrailMap, level: Int, assembling: Bool = false) -> SCNNode {
        let habitat = map.areas[0].habitat, palette = habitat.farmPalette
        let enclosure = SCNNode(), root = SCNNode(), r = TrailMap.pastureSize(level), home = TrailMap.ranchCenter
        func addRun(_ pieces: SCNNode, midpoint: TrailPoint, delay: Double) {
            guard assembling else { root.addChildNode(pieces); return }
            let section = pieces.flattenedClone()
            root.addChildNode(section)
            let finalPosition = section.simdPosition
            section.simdPosition -= PlanetSurface.normal(midpoint) * 0.60
            section.opacity = 0
            let rise = SCNAction.move(to: SCNVector3(finalPosition), duration: 0.42)
            rise.timingMode = .easeOut
            section.runAction(.sequence([.wait(duration: delay), .group([rise, .fadeIn(duration: 0.24)])]))
        }
        func side(_ start: TrailPoint,_ end: TrailPoint, delay: Double) {
            let posts = SCNNode(), rails = SCNNode()
            let count = max(1,Int(ceil(simd_distance(start,end)/1.55)))
            var last: SIMD3<Float>?
            var lastLower: SIMD3<Float>?
            for i in 0...count {
                let p = home+start+(end-start)*(Float(i)/Float(count)), h = map.areas[0].elevation(at:p)
                let post = box(posts,palette.wall,0,0,0,0.17,0.75,0.19,bevel:0.055)
                PlanetSurface.place(post,at:p,height:h+0.30)
                let rail = PlanetSurface.point(p,h+0.40)
                if let last { beam(rails,palette.trim,last,rail,0.064) }
                last = rail
                if level >= 2 {
                    let lower = PlanetSurface.point(p,h+0.18)
                    if let lastLower { beam(rails,palette.frame,lastLower,lower,0.045) }
                    lastLower = lower
                }
            }
            let midpoint = home + (start + end) / 2
            addRun(posts, midpoint: midpoint, delay: delay)
            addRun(rails, midpoint: midpoint, delay: delay + 0.33)
        }
        for sign: Float in [-1,1] {
            let delay = sign < 0 ? 0.36 : 0.72
            side([-r.x,sign*r.y],[-1.12,sign*r.y], delay: delay)
            side([1.12,sign*r.y],[r.x,sign*r.y], delay: delay + 0.08)
            side([sign*r.x,-r.y],[sign*r.x,r.y], delay: delay + 0.16)
            if level > 0 {
                let gate = SCNNode(), p = home + [0,sign*r.y]
                let height = 1.36 + 0.22*Float(level)
                for post: Float in [-1.12,1.12] {
                    box(gate,palette.frame,post,height/2,0,0.22,CGFloat(height),0.23)
                    box(gate,palette.trim,post,height-0.19,0,0.31,0.12,0.32)
                    oval(gate,palette.lamp,post,height,0,0.15,0.20,0.15,glow:level>=2)
                }
                if level >= 2 {
                    box(gate,palette.frame,0,height-0.02,0,2.32,0.16,0.19)
                    for x: Float in [-0.7,0,0.7] {
                        box(gate,palette.roof,x,height-0.23,0,0.25,0.36,0.045)
                    }
                }
                let arch = SCNNode()
                arch.addChildNode(gate.flattenedClone())
                if level >= 3 {
                    arch.addChildNode(farmRoof(habitat,width:2.85,depth:1.06,rise:0.63,at:[0,height,0]))
                }
                if level >= 4 {
                    let lantern = SCNNode()
                    box(lantern,palette.wall,0,height+0.59,0,0.51,0.50,0.43)
                    oval(lantern,palette.lamp,0,height+0.59,sign*0.22,0.15,0.17,0.05,glow:true)
                    arch.addChildNode(lantern.flattenedClone())
                    arch.addChildNode(farmRoof(habitat,width:0.85,depth:0.75,rise:0.60,at:[0,height+0.82,0]))
                }
                PlanetSurface.place(arch,at:p,height:map.areas[0].elevation(at:p))
                enclosure.addChildNode(arch)
                if assembling {
                    arch.scale = .init(0.93, 0.12, 0.93)
                    arch.opacity = 0
                    let grow = SCNAction.scale(to: 1, duration: 0.45)
                    grow.timingMode = .easeOut
                    arch.runAction(.sequence([.wait(duration: delay + 0.77), .group([grow, .fadeIn(duration: 0.18)])]))
                }
            }
        }
        if assembling {
            enclosure.addChildNode(root)
            enclosure.runAction(.sequence([.wait(duration: 2), .run { fence in
                fence.addChildNode(root.flattenedClone())
                root.removeFromParentNode()
            }]), forKey: "construction")
        } else {
            enclosure.addChildNode(root.flattenedClone())
        }
        return enclosure
    }
}
