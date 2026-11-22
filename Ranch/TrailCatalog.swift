import Foundation
import simd

typealias TrailPoint = SIMD2<Float>

/// Local trail coordinates follow meridians and parallels around the planet.
enum PlanetSurface {
    static let radius: Float = 25.5
    static func frame(_ p: TrailPoint) -> simd_quatf {
        let latitude = atan(p.x / radius)
        let longitude = (p.y - TrailMap.ranchCenter.y) / radius
        return simd_quatf(angle:longitude,axis:[1,0,0]) * simd_quatf(angle:-latitude,axis:[0,0,1])
    }

    static func point(_ p: TrailPoint, _ elevation: Float) -> SIMD3<Float> {
        normal(p)*(radius+elevation)
    }

    static func chart(_ world: SIMD3<Float>, near y: Float) -> TrailPoint {
        let n = simd_normalize(world)
        let z = atan2(n.z,n.y)*radius + TrailMap.ranchCenter.y
        let turn = 2*Float.pi*radius
        return [radius*n.x/max(0.0001,hypot(n.y,n.z)), z+((y-z)/turn).rounded()*turn]
    }

    static func scale(at p: TrailPoint) -> Float {
        max(0.38,1/sqrt(1+pow(p.x/radius,2)))
    }


    static func normal(_ p: TrailPoint) -> SIMD3<Float> {
        let x = p.x/radius, longitude = (p.y-TrailMap.ranchCenter.y)/radius
        return SIMD3<Float>(x,cos(longitude),sin(longitude))/sqrt(1+x*x)
    }

    // World-space lengths of the two chart axes at this latitude.
    static func metric(at p: TrailPoint, height: Float) -> TrailPoint {
        let cosineSquared = 1/(1+pow(p.x/radius,2))
        return TrailPoint(cosineSquared,sqrt(cosineSquared))*(1+height/radius)
    }
}

enum TrailSite: Hashable {
    case ranch
    case field(Habitat)

    var key: String {
        switch self {
        case .ranch: "ranch"
        case .field(let habitat): habitat.rawValue
        }
    }
}

enum WildBehavior: String {
    case hopper, burrow, canopy

    var clue: String {
        switch self {
        case .hopper: String(localized: "Bounces in the open")
        case .burrow: String(localized: "Leaves a trembling mound")
        case .canopy: String(localized: "Hides in rustling cover")
        }
    }
}

struct WildNest: Identifiable {
    let id: String
    let site: TrailSite
    let kind: MoldKind
    let behavior: WildBehavior
    let area: Int
    var position: TrailPoint
    var requiresSurvey = true
}

struct TrailArea: Identifiable {
    let id: Int
    let name: String
    let center: TrailPoint
    let radius: TrailPoint
    let height: Float
    let cost: Int
    let grade: TrailPoint
    let habitat: Habitat
    let surfaceRadii: TrailPoint
    let reliefScale: Float
    var landings: [Landing] = []
    var bridgeBeds: [TrailBridgeBed] = []

    init(id: Int, name: String, center: TrailPoint, radius: TrailPoint, height: Float, cost: Int,
         grade: TrailPoint = .zero, habitat: Habitat = .cave) {
        self.id = id
        self.name = name
        self.center = center
        self.radius = radius
        self.cost = cost
        self.grade = grade
        self.habitat = habitat
        surfaceRadii = radius * PlanetSurface.metric(at:center,height:0)
        reliefScale = min(1,simd_reduce_min(surfaceRadii)/12)
        self.height = min(height,0.52) + max(0,height-0.52)*reliefScale
    }

    var sceneryFraction: Float { min(1,surfaceRadii.x*surfaceRadii.y/180) }
    var isCompact: Bool { simd_reduce_min(surfaceRadii)<8 }

    struct Landing {
        let point: TrailPoint
        let metric: TrailPoint
        let height: Float
        let halfWidth: Float
    }

    func foragingSpots(count: Int) -> [TrailPoint] {
        let metric = surfaceRadii/radius
        var clearOf = landings.map(\.point)
        if habitat.secret.area == id { clearOf.append(center+radius*habitat.secret.offset) }
        if id == 2 { clearOf.append(center+[1,-2]) }
        let pool = habitat == .space || habitat == .saltern
        var candidates: [TrailPoint] = []
        for ring: Float in [0.32,0.55,0.73] {
            for i in 0..<16 {
                let angle = Float(i)*(.pi/8)+Float(id)*0.74
                let p = center+radius*TrailPoint(cos(angle),sin(angle))*ring
                if supportsWildMold(at:p) && (!pool || poolFraction(at:p)>1.16) { candidates.append(p) }
            }
        }
        var spots: [TrailPoint] = []
        for _ in 0..<count {
            func clearance(_ p: TrailPoint) -> Float {
                clearOf.reduce(Float.greatestFiniteMagnitude) { min($0,simd_length_squared((p-$1)*metric)) }
            }
            guard let best = candidates.max(by:{ clearance($0) < clearance($1) }) else { break }
            spots.append(best)
            clearOf.append(best)
        }
        return spots
    }

    func supportsWildMold(at p: TrailPoint) -> Bool {
        // Keep the whole body inland, even where latitude compresses one chart axis.
        let margin = 0.48/PlanetSurface.metric(at:p,height:height)
        let interior = simd_max(radius-margin,TrailPoint(repeating:0.01))
        return insideShore((p-center)/interior)
    }
    var hasCreek: Bool { id == 0 && habitat != .forest && habitat != .yurt && habitat != .yacht && habitat != .rift && habitat != .saltern && habitat != .tuft }

    func canopyBase(for nest: WildNest) -> TrailPoint {
        let offset = TrailPoint(0,-1.38*(0.48+0.52*reliefScale))/PlanetSurface.metric(at:nest.position,height:height)
        return contains(nest.position+offset,inset:0.3) ? nest.position+offset : nest.position-offset
    }

    func shoreline(_ angle: Float) -> Float {
        let seed = Float(id) * 1.71 + center.y * 0.031
        return 1 + 0.082*sin(3*angle+seed) + 0.056*cos(5*angle-seed) + 0.033*sin(8*angle+seed)
    }

    func creek(at x: Float) -> (center: Float, width: Float) {
        var width: Float = 1.1+0.37*cos(0.36*x)
        if habitat == .apartment {
            let reach = x<0 ? radius.x*0.80 : radius.x*0.74
            width = max(0.055,1-Self.ramp(reach-2.2,reach,abs(x)))*(0.72+2.35*exp(-pow((x+7)/3.4,2)))
        }
        if habitat == .space { width += 0.6 }
        return (center.y+1.2+2.4*sin(0.25*x)+0.62*sin(0.52*x+0.5),width)
    }

    func meadowHeight(at point: TrailPoint) -> Float {
        let offset = (point-center)/radius
        let d = offset*(0.40+0.60*reliefScale)
        let base = height + reliefScale*(simd_dot(point-center,grade) + 0.21*sin(d.x*4.7+d.y)*cos(d.y*4.2))
        let terrain: Float
        switch habitat {
        case .forest:
            let ridge = 0.48+0.32*sin(5*d.x+2*d.y)+0.21*cos(7*d.y-d.x)
            let ledges = 1.8*Self.ramp(0.35,0.52,ridge)+1.25*Self.ramp(0.68,0.80,ridge)
            terrain = 2.4*ridge+(ledges-2.4*ridge)*reliefScale*reliefScale
        case .yurt:
            let spine = 0.51+0.32*sin(4.6*d.x+2.8*d.y)+0.24*cos(4*d.y-d.x)
            let ledges = 3.0*Self.ramp(0.30,0.52,spine)+3.6*Self.ramp(0.65,0.83,spine)+1.8*max(0,spine)
            terrain = 4.5*spine+(ledges-4.5*spine)*reliefScale*reliefScale
        case .apartment:
            let meters = offset*surfaceRadii
            let crest = 0.5+0.5*sin(meters.x*0.27+meters.y*0.12+0.9*sin(d.y*2.6))
            terrain = 3.4*pow(crest,1.65)*(1+0.18*sin(d.y*3))
        case .yacht:
            let crater = simd_length((d-[-0.19,-0.20])*[1.15,1.0])
            terrain = 4.9*max(0,1-abs(crater-0.27)/0.52) + 0.55*abs(sin(d.x*9+d.y*4))
        case .rift:
            if id == TrailMap.riftSummit {
                let peak = center + TrailMap.riftCrestOffset
                let fromPeak = point - peak
                let foreSlope = radius.y - TrailMap.riftCrestOffset.y
                let backSlope = radius.y + TrailMap.riftCrestOffset.y
                let east = fromPeak.x / radius.x
                let south = fromPeak.y / (fromPeak.y >= 0 ? foreSlope : backSlope)
                let angle = atan2(south, east)
                let outsideTrail = Self.ramp(1.5, 5.5, abs(fromPeak.x))
                let shoulder = 1 + outsideTrail * (0.11 * sin(3 * angle + 0.7) + 0.06 * cos(7 * angle))
                let flank = min(1, simd_length(TrailPoint(east, south)) / shoulder)
                let easing: Float = 0.15
                let descent: Float
                if flank < easing {
                    descent = flank * flank / (2 * easing)
                } else if flank > 1 - easing {
                    descent = 1 - easing - (1 - flank) * (1 - flank) / (2 * easing)
                } else {
                    descent = flank - easing * 0.5
                }
                let crest = 15.6 * (1 - descent / (1 - easing))
                let gullies = outsideTrail * 3.4 * flank * (1 - flank) * sin(5 * angle + flank * 4)
                let slope = base + crest + gullies
                let distance = simd_length(fromPeak * TrailPoint(1, 1.10))
                guard distance < 11.8 else { return slope }

                // Project the summit onto a common plane so the planet's curvature doesn't tilt the court.
                let projection = simd_dot(PlanetSurface.normal(peak), PlanetSurface.normal(point))
                let level = (PlanetSurface.radius + height + 12.2) / projection - PlanetSurface.radius
                let trail = (1 - Self.ramp(1.9, 3.15, abs(fromPeak.x))) * Self.ramp(0, 2.8, fromPeak.y)
                let court = (1 - Self.ramp(6.45, 11.8, distance)) * (1 - trail)
                let widened = slope + max(0, level + 0.7 - slope) * court
                let seam = max(0, 0.7 - abs(widened - level))
                return min(widened, level) - seam * seam / 2.8
            }
            let peak = max(0,1-simd_length(d-[0,-0.13]))
            terrain = 3.5*peak*peak + 1.15*abs(sin(d.x*5.7+d.y*2.1))
        case .saltern: terrain = 0.08*cos(d.x*5+d.y*3)
        case .tuft:
            let roll = sin(3.4*d.x+1.7*d.y)+0.65*cos(4.3*d.y-1.9*d.x)
            terrain = 1.4+1.15*roll
        case .space: terrain = 0.26*sin(d.x*6.2+d.y*4.8)
        default: return base
        }
        let yard = abs(point-TrailMap.ranchCenter)
        let clear = id == 0 ? Self.ramp(0,5.0,max(yard.x-6.9,yard.y-5.2)) : 1
        return base+terrain*reliefScale*clear*(0.55+0.45*(1-Self.ramp(0.78,1.06,simd_length(offset))))
    }

    private static func ramp(_ a: Float,_ b: Float,_ x: Float) -> Float {
        let t = min(1,max(0,(x-a)/(b-a)))
        return t*t*(3-2*t)
    }

    var poolCenter: TrailPoint {
        center + radius*(habitat == .saltern && id == 0 ? TrailPoint(-0.53,-0.28) : TrailPoint(-0.48,0.37))
    }
    var poolRadius: TrailPoint { radius*(habitat == .saltern ? TrailPoint(0.32,0.21) : TrailPoint(0.24,0.14)) }
    var poolWater: Float { meadowHeight(at:poolCenter)-0.07 }

    func poolEdge(_ a: Float) -> Float {
        1+0.14*cos(a*3+Float(id))+0.085*sin(5*a-0.6)
    }

    func poolFraction(at p: TrailPoint) -> Float {
        let d = (p-poolCenter)/poolRadius
        return simd_length(d)/poolEdge(atan2(d.y,d.x))
    }

    func elevation(at point: TrailPoint) -> Float {
        var result = naturalElevation(at:point)
        if habitat == .rift && id == 7 {
            let threshold = center + radius * habitat.secret.offset
            let metric = PlanetSurface.metric(at: threshold, height: height)
            let distance = simd_length((point - threshold) * metric)
            if distance < 2.8 {
                let floor = naturalElevation(at: threshold)
                result = floor + (result - floor) * Self.ramp(1.55, 2.8, distance)
            }
        }
        for landing in landings {
            let delta = (point-landing.point)*landing.metric
            let outer = landing.halfWidth+1.8
            guard simd_length_squared(delta) < outer*outer else { continue }
            let blend = Self.ramp(landing.halfWidth+0.30,outer,simd_length(delta))
            let seamHeight = habitat == .rift && id == TrailMap.riftSummit
                ? naturalElevation(at: [landing.point.x, point.y]) : landing.height
            result = seamHeight + (result - seamHeight) * blend
        }
        for bed in bridgeBeds {
            if habitat == .rift && id == TrailMap.riftSummit && bed.span.area == id && point.y < bed.span.end.y { continue }
            result = bed.trimGround(result,at:point)
        }
        return result
    }

    private func naturalElevation(at point: TrailPoint) -> Float {
        let meadow = meadowHeight(at:point)
        let base = hasCreek ? creekBed(at:point,bankHeight:meadow) : meadow
        guard habitat == .space || habitat == .saltern else { return base }
        let d = (point-poolCenter)/poolRadius
        guard simd_length_squared(d)<2.2 else { return base }
        let r = simd_length(d)/poolEdge(atan2(d.y,d.x))
        guard r<1.2 else { return base }
        let shore = poolWater-0.28*(1-Self.ramp(0.62,1,r))
        return shore+(base-shore)*Self.ramp(1,1.2,r)
    }

    func coastHeight(at point: TrailPoint, fraction: Float) -> Float {
        let height = elevation(at:point)
        let h: Float
        if fraction <= 1.022 { h = height-0.14*max(0,(fraction-1)/0.022) }
        else if fraction <= 1.044 { h = height-0.14 + (-0.03-height+0.14)*((fraction-1.022)/0.022) }
        else { h = -0.03-0.16*((fraction-1.044)/0.041) }
        return hasCreek ? creekBed(at:point,bankHeight:h) : h
    }

    func coastFraction(at point: TrailPoint) -> Float {
        let offset = (point-center)/radius
        return simd_length(offset)/shoreline(atan2(offset.y,offset.x))
    }

    func creekSurface(at point: TrailPoint) -> Float {
        let coast = coastFraction(at:point)
        let plunge = min(1,max(0,(coast-0.976)/0.065))
        let drop = plunge*plunge*(3-2*plunge)
        let upstream = height-0.09-0.15*min(1,abs(point.x-center.x)/radius.x)
        return upstream + (-0.158-upstream)*drop
    }

    func creekBed(at point: TrailPoint, bankHeight: Float) -> Float {
        if habitat == .apartment && abs(point.x) > radius.x*(point.x<0 ? 0.80 : 0.74) { return bankHeight }
        let channel = creek(at:point.x)
        let across = abs(point.y-channel.center)/channel.width
        guard across < 1.36 else { return bankHeight }
        let water = creekSurface(at:point)
        let bank = min(1,max(0,(across-0.72)/0.64))
        let floor = water-0.31
        return min(bankHeight, floor+(max(bankHeight,water+0.22)-floor)*bank*bank*(3-2*bank))
    }

    func walkingHeight(at point: TrailPoint) -> Float {
        if hasCreek, abs(point.x)<0.93, abs(point.y-creek(at:0).center)<2.20 {
            return meadowHeight(at:point)+0.12
        }
        return elevation(at:point)
    }

    func contains(_ point: TrailPoint, inset: Float = 0) -> Bool {
        insideShore((point-center)/(radius-SIMD2(repeating:inset)))
    }

    private func insideShore(_ offset: TrailPoint) -> Bool {
        let r2 = simd_length_squared(offset)
        // The three coastline waves can vary the unit radius by at most 0.171.
        if r2 < 0.828*0.828 { return true }
        if r2 > 1.172*1.172 { return false }
        return sqrt(r2) <= shoreline(atan2(offset.y,offset.x))
    }
}

struct TrailCrossing {
    let start: TrailPoint
    let end: TrailPoint
    let startHeight: Float
    let endHeight: Float
    let width: Float
    let gateAt: Float
    let area: Int
    let fromArea: Int
    let fungus: Bool
    private let origin: SIMD3<Float>
    private let forward: SIMD3<Float>
    let sideAxis: SIMD3<Float>
    private let angle: Float
    let length: Float
    var caps: Int { max(2,Int(ceil(length/3.3))) }

    init(start: TrailPoint, end: TrailPoint, startHeight: Float, endHeight: Float, width: Float,
         gateAt: Float, area: Int, fromArea: Int = 0, fungus: Bool = false) {
        self.start = start; self.end = end
        self.startHeight = startHeight; self.endHeight = endHeight; self.width = width
        self.gateAt = gateAt; self.area = area; self.fromArea = fromArea; self.fungus = fungus
        origin = PlanetSurface.normal(start)
        let finish = PlanetSurface.normal(end), axis = simd_cross(finish,origin)
        sideAxis = simd_normalize(axis)
        forward = simd_cross(origin,sideAxis)
        angle = atan2(simd_length(axis),simd_dot(origin,finish))
        length = angle*(PlanetSurface.radius+(startHeight+endHeight)*0.5)
    }

    func normal(at t: Float, offset: Float = 0) -> SIMD3<Float> {
        let center = origin*cos(t*angle) + forward*sin(t*angle)
        guard offset != 0 else { return center }
        let bank = offset/(PlanetSurface.radius+height(at:t))
        return center*cos(bank) + sideAxis*sin(bank)
    }

    func point(at t: Float, offset: Float = 0) -> TrailPoint {
        PlanetSurface.chart(normal(at:t,offset:offset),near:start.y+(end.y-start.y)*t)
    }

    func yaw(at t: Float) -> Float {
        let tangent = simd_cross(normal(at:t),sideAxis)
        let local = PlanetSurface.frame(point(at:t)).inverse.act(tangent)
        return atan2(local.x,local.z)
    }

    func lineProgress(_ point: TrailPoint) -> Float {
        let n = PlanetSurface.normal(point)
        return atan2(simd_dot(n,forward),simd_dot(n,origin))/angle
    }

    func progress(on n: SIMD3<Float>, inset: Float = 0) -> Float? {
        let side = simd_dot(n,sideAxis), along = simd_dot(n,forward), front = simd_dot(n,origin)
        guard abs(side)*PlanetSurface.radius <= width*0.5, along >= -0.00001, front > 0 else { return nil }
        let t = atan2(along,front)/angle
        guard t <= 1.0001, abs(asin(side))*(PlanetSurface.radius+height(at:t)) <= width*0.5-inset+0.0001 else { return nil }
        return min(1,max(0,t))
    }

    func offset(of point: TrailPoint, at t: Float) -> Float {
        asin(max(-1,min(1,simd_dot(PlanetSurface.normal(point),sideAxis))))*(PlanetSurface.radius+height(at:t))
    }
    func height(at t: Float) -> Float {
        let arc = sin(.pi*t)
        let rise = fungus ? arc*(min(2.25,length*0.13)+0.07*pow(sin(.pi*t*Float(caps)),2)) : 0.15*arc
        return startHeight+(endHeight-startHeight)*t+rise
    }
    var gate: TrailPoint { point(at: gateAt) }
    var direction: TrailPoint { simd_normalize(end - start) }
}

struct TrailBridgeBed {
    let span: TrailCrossing
    private let low, high: TrailPoint

    init(_ span: TrailCrossing) {
        self.span = span
        var low = span.start, high = span.start
        for i in 0...12 {
            let t = Float(i)/12
            for side: Float in [-1,1] {
                let p = span.point(at:t,offset:side*span.width/2)
                let pad = 2.4/PlanetSurface.metric(at:p,height:0)
                low = simd_min(low,p-pad)
                high = simd_max(high,p+pad)
            }
        }
        self.low = low
        self.high = high
    }

    func overlaps(_ area: TrailArea) -> Bool {
        let extent = area.radius*1.18
        return simd_reduce_min(high-(area.center-extent)) >= 0 && simd_reduce_min((area.center+extent)-low) >= 0
    }

    func trimGround(_ h: Float, at p: TrailPoint) -> Float {
        guard p.x >= low.x, p.x <= high.x, p.y >= low.y, p.y <= high.y else { return h }
        let t = span.lineProgress(p), clamped = min(1,max(0,t))
        let deck = span.height(at:clamped)
        guard h > deck else { return h }
        let pastEnd = abs(t-clamped)*span.length
        let pastSide = max(0,abs(span.offset(of:p,at:clamped))-span.width/2)
        let blend = min(1,max(0,(hypot(pastEnd,pastSide)-0.40)/1.65))
        return deck+(h-deck)*blend*blend*(3-2*blend)
    }
}

struct TrailTrack {
    let points: [TrailPoint]
    let centerline: [TrailPoint]
    let width: Float

    init(points: [TrailPoint], width: Float) {
        self.points = points
        self.width = width
        var curve: [TrailPoint] = []
        for i in 0..<(points.count - 1) {
            let a = points[max(0,i-1)], b = points[i], c = points[i+1], d = points[min(i+2,points.count-1)]
            for step in 0..<8 {
                let t = Float(step) / 8, t2 = t * t, t3 = t2 * t
                let x = b * 2 + (c-a) * t
                let y = (a*2 - b*5 + c*4 - d) * t2
                let z = (-a + b*3 - c*3 + d) * t3
                curve.append((x + y + z) * 0.5)
            }
        }
        if let last = points.last { curve.append(last) }
        centerline = curve
    }

    func distance(to point: TrailPoint) -> Float {
        trailDistance(from: point, along: centerline)
    }
}

private func trailDistance(from point: TrailPoint, along line: [TrailPoint]) -> Float {
    var distance: Float = .infinity
    for (start, end) in zip(line, line.dropFirst()) {
        let axis = end - start
        let progress = max(0, min(1, simd_dot(point - start, axis) / max(0.001, simd_length_squared(axis))))
        distance = min(distance, simd_distance(start + axis * progress, point))
    }
    return distance
}

struct TrailRockClearance {
    private let corridors: [(centerline: [TrailPoint], halfWidth: Float, low: TrailPoint, high: TrailPoint)]
    private let interactionPoints: [TrailPoint]

    init(map: TrailMap) {
        let paths: [([TrailPoint],Float)] = map.areas.flatMap { area in
            map.tracks(in: area).map { track in
                (track.centerline.map { $0 + area.center }, track.width * 0.60)
            }
        } + map.crossings.map { ([$0.start, $0.end], $0.width * 0.5 + 0.28) }
        corridors = paths.map { points,width in
            (points,width,points.reduce(TrailPoint(repeating:.infinity),simd_min),
             points.reduce(TrailPoint(repeating:-.infinity),simd_max))
        }
        interactionPoints = [map.start] + map.riftLandmarks + (map.secretEntrance.map { [$0.point, $0.approach] } ?? [])
            + map.markers.map(\.at) + map.wildlife.map(\.position)
    }

    func fits(at point: TrailPoint, radius: Float) -> Bool {
        corridors.allSatisfy { corridor in
            let margin = corridor.halfWidth+radius+0.65
            if point.x < corridor.low.x-margin || point.x > corridor.high.x+margin ||
                point.y < corridor.low.y-margin || point.y > corridor.high.y+margin { return true }
            return trailDistance(from:point,along:corridor.centerline) > margin
        }
    }

    func site(near preferred: TrailPoint, radius: Float, in area: TrailArea) -> TrailPoint? {
        func usable(_ point: TrailPoint) -> Bool {
            area.contains(point, inset: 0.4) && fits(at: point, radius: radius)
                && !interactionPoints.contains { simd_distance($0, point) < radius + 0.88 }
        }
        if usable(preferred) { return preferred }
        for distance in 1...10 {
            for direction in 0..<16 {
                let angle = Float(direction) * .pi / 8
                let point = preferred + TrailPoint(cos(angle), sin(angle)) * Float(distance)
                if usable(point) { return point }
            }
        }
        return nil
    }

    static func footprint(_ xRadius: Float, _ height: Float, _ zRadius: Float) -> Float {
        max(xRadius, zRadius) * 1.29 + height * 0.12
    }
}

struct TrailMarker: Identifiable {
    let id: String
    let area: Int
    let at: TrailPoint
    let title: String
    let passage: String
}

struct TrailMap {
    let site: TrailSite
    let name: String
    let areas: [TrailArea]
    let crossings: [TrailCrossing]
    let wildlife: [WildNest]
    let markers: [TrailMarker]
    let start: TrailPoint
    var outerIslets: [TrailArea] = []
    var isletRegions: [Int] = []

    struct IsletLandmark {
        let area: Int
        let point: TrailPoint
        let radius: Float
    }

    func isletLandmarks(sentries: [TrailPoint] = []) -> [IsletLandmark] {
        var reserved: [(center: SIMD3<Float>, radius: Float)] = []
        func reserve(_ p: TrailPoint, _ clearance: Float) {
            reserved.append((PlanetSurface.point(p,0),clearance))
        }
        for nest in wildlife {
            reserve(nest.position,0.86)
            if nest.behavior == .canopy { reserve(areas[nest.area].canopyBase(for:nest),0.85) }
        }
        for marker in markers { reserve(marker.at,0.92) }
        for sentry in sentries { reserve(sentry,0.95) }
        if let entrance = secretEntrance {
            for p in [entrance.point,entrance.approach,entrance.back] { reserve(p,1.25) }
        }

        for span in crossings {
            let steps = max(2,Int(ceil(span.length/0.5)))
            for i in 0...steps { reserve(span.point(at:Float(i)/Float(steps)),span.width/2+0.28) }
        }
        for area in areas {
            for bank in area.landings {
                let steps = max(1,Int(ceil(simd_length((bank.point-area.center)*bank.metric)/0.45)))
                for i in 0...steps { reserve(area.center+(bank.point-area.center)*Float(i)/Float(steps),0.66) }
            }
        }
        var landmarks: [IsletLandmark] = []
        for area in areas.filter(\.isCompact)+outerIslets {
            let shore = (0..<64).map { i in
                let a = Float(i)*(.pi/32)
                return PlanetSurface.point(area.center+area.radius*TrailPoint(cos(a),sin(a))*area.shoreline(a),0)
            }
            let center = PlanetSurface.point(area.center,0)
            let reach = shore.reduce(Float(0)) { max($0,simd_distance($1,center)) }
            let nearby = reserved.filter { simd_distance($0.center,center)<reach+$0.radius+2 }
            var best: IsletLandmark?
            var bestScore: Float = -.infinity
            for ring: Float in [0.28,0.49,0.67,0.82] {
                for i in 0..<32 {
                    let a = Float(i)*(.pi/16) + Float(area.id)
                    let d = TrailPoint(cos(a),sin(a))*ring
                    let p = area.center+area.radius*d*area.shoreline(a)
                    guard case .land(let top) = surface(at:p,inset:0,accessible:{ _ in true }), top.id == area.id else { continue }
                    if (area.habitat == .space || area.habitat == .saltern) && area.poolFraction(at:p)<1.4 { continue }
                    let world = PlanetSurface.point(p,0)
                    let fromShore = shore.reduce(Float.infinity) { min($0,simd_distance(world,$1)) }
                    let room = nearby.reduce(fromShore) { min($0,simd_distance(world,$1.center)-$1.radius) }
                    let radius = min(1.15,room-0.10)
                    guard radius >= 0.30 else { continue }
                    // Prefer the far shoulder so the keeper remains visible from the trail.
                    let score = radius-0.24*d.y-0.08*d.x
                    if score > bestScore {
                        bestScore = score
                        best = .init(area:area.id,point:p,radius:radius)
                    }
                }
            }
            if let best {
                landmarks.append(best)
                reserve(best.point,best.radius+0.8)
            }
        }
        return landmarks
    }

    static let riftSummit = 2
    static let riftCrestOffset: TrailPoint = [0, -7.1]
    var riftPortal: TrailPoint { areas[Self.riftSummit].center + Self.riftCrestOffset }
    var riftAscent: TrailCrossing? { site == .field(.rift) ? crossings.first { $0.area == Self.riftSummit } : nil }

    func guardianPrison(_ index: Int) -> TrailPoint {
        let angle = 0.84 + Float(index) * (2 * .pi - 1.68) / 8
        let metric = PlanetSurface.metric(at: riftPortal, height: areas[Self.riftSummit].elevation(at: riftPortal))
        return riftPortal + TrailPoint(sin(angle) * 8.45, cos(angle) * 6.90) / metric
    }

    var riftLandmarks: [TrailPoint] {
        guard site == .field(.rift) else { return [] }
        return [riftPortal] + (0..<RiftJourney.guardianCount).map(guardianPrison)
    }

    func onRiftCrown(_ point: TrailPoint) -> Bool {
        guard site == .field(.rift) else { return false }
        let delta = (point - riftPortal) * TrailPoint(1, 1.10)
        return simd_length_squared(delta) < 8.9 * 8.9
    }

    func onRiftApproach(_ point: TrailPoint) -> Bool {
        guard let ascent = riftAscent else { return false }
        return point.y >= riftPortal.y && point.y <= ascent.start.y && abs(point.x) < 2.3
    }

    func riftRockFace(at point: TrailPoint) -> Bool {
        guard site == .field(.rift), !onRiftCrown(point), !onRiftApproach(point) else { return false }
        let mountain = areas[Self.riftSummit]
        guard mountain.coastFraction(at: point) <= 1.045 else { return false }
        if point.y > mountain.center.y + mountain.radius.y * 0.73, abs(point.x) < 5.3 { return false }
        return true
    }

    static let planetScale: Float = 0.32
    static let ranchCenter = TrailPoint(0,39) * planetScale
    var ranchName: String { site == .field(.cave) ? String(localized: "Sporebell Ranch") : String(localized: "\(name) Ranch") }
    static func pastureSize(_ level: Int) -> TrailPoint {
        // Later expansions follow the ridge to keep both gates on the trail.
        let width = 18 + 3 * Float(level)
        return TrailPoint(width, 14 + 1.7 * Float(min(3, level))) * planetScale
    }
    func inPasture(_ point: TrailPoint,level: Int,inset: Float = 0) -> Bool {
        let p = point-Self.ranchCenter, size = Self.pastureSize(level)
        return abs(p.x) <= size.x-inset && abs(p.y) <= size.y-inset
    }
    static let ranchRowDepth: Float = 2.45
    static let nurseryLot = RanchLot(center:ranchCenter + [-1.8,ranchRowDepth], size:[2.17,1.93],
                                     entrance:ranchCenter + [-1.8,ranchRowDepth+1.38])
    var nursery: TrailPoint { Self.nurseryLot.center }

    var dock: TrailPoint { Self.ranchCenter + [-3.5,-1.6] }

    func trailToRift(in area: TrailArea) -> TrailTrack? {
        guard site == .field(.rift), let next = crossings.first(where: {
            $0.fromArea == area.id && [3, 4, 5, Self.riftSummit].contains($0.area)
        }) else { return nil }
        let end = next.start - area.center
        if area.id == 0 {
            let yard = Self.ranchCenter - area.center
            return TrailTrack(points: [yard + [0, -2.0], yard + [0, -6.2], end * 0.55, end], width: 2.75)
        }
        guard let previous = crossings.first(where: { $0.area == area.id }) else { return nil }
        return TrailTrack(points: [previous.end - area.center, .zero, end], width: 2.75)
    }

    func tracks(in area: TrailArea) -> [TrailTrack] {
        let center = area.center
        if area.id == Self.riftSummit, let approach = riftAscent {
            return [TrailTrack(points: [approach.end - center, Self.riftCrestOffset], width: 3.05)]
        }
        let ends = crossings.compactMap { crossing -> TrailPoint? in
            if crossing.fromArea == area.id { return crossing.start-center }
            if crossing.area == area.id { return crossing.end-center }
            return nil
        }
        // A foraging loop keeps the interior of each region worth visiting.
        let r = area.radius
        let loop: [TrailPoint] = [[0,0],[r.x*0.32,-r.y*0.24],[r.x*0.57,-r.y*0.05],
                                  [r.x*0.31,r.y*0.30],[0,0]]
        var tracks = ends.map { end in
            let bend = TrailPoint(-end.y,end.x)*0.105
            return TrailTrack(points:[[0,0],end*0.28+bend,end*0.64-bend*0.65,end],width:3.05)
        } + [TrailTrack(points:loop,width:2.25)]
        if area.id == 0 {
            let yard = Self.ranchCenter-center
            tracks.append(.init(points:[[0,0],[-1.8,7],yard+[0,-21],yard, yard+[0,20],[0,r.y]],width:3.1))
            tracks.append(.init(points:[yard, yard+[2.9,-1.4],yard+[7.4,-1.7]],width:1.65))
        }
        if let route = trailToRift(in: area) { tracks.append(route) }
        return tracks
    }

    func access(to id: Int, gates: Set<String>) -> Bool {
        var region = id
        while region != 0 {
            if areas[region].cost > 0 && !gates.contains(gateID(region)) { return false }
            guard let inbound = crossings.first(where:{ $0.area == region }) else { return false }
            region = inbound.fromArea
        }
        return true
    }

    func gateID(_ area: Int) -> String { "\(site.key).\(area)" }

    enum Surface {
        case bridge(TrailCrossing, Float)
        case shore(Float)
        case land(TrailArea)

        func height(at point: TrailPoint) -> Float {
            switch self {
            case .bridge(let bridge,let progress): bridge.height(at:progress)
            case .shore(let height): height
            case .land(let area): area.walkingHeight(at:point)
            }
        }
    }

    func surface(at point: TrailPoint, inset: Float = 0.27, accessible: (Int) -> Bool) -> Surface? {
        let normal = PlanetSurface.normal(point)
        for crossing in crossings {
            guard let t = crossing.progress(on:normal,inset:inset) else { continue }
            if accessible(crossing.fromArea) && (t < crossing.gateAt-0.018 || accessible(crossing.area)) {
                return .bridge(crossing,t)
            }
        }
        var surface: Surface?
        func consider(_ area: TrailArea, region: Int) {
            let d = (point-area.center)/area.radius
            guard simd_length_squared(d) < 1.52, accessible(region) else { return }
            let candidate: Surface
            if area.contains(point,inset:0) { candidate = .land(area) }
            else {
                let fraction = area.coastFraction(at:point)
                guard fraction <= 1.044 else { return }
                candidate = .shore(area.coastHeight(at:point,fraction:fraction))
            }
            if surface == nil || candidate.height(at:point) > surface!.height(at:point) { surface = candidate }
        }
        for area in areas { consider(area,region:area.id) }
        for (index,islet) in outerIslets.enumerated() { consider(islet,region:isletRegions[index]) }
        return surface
    }

    func height(at point: TrailPoint, gates: Set<String>, inset: Float = 0.27) -> Float? {
        guard !riftRockFace(at: point) else { return nil }
        return surface(at:point,inset:inset) { access(to:$0,gates:gates) }?.height(at:point)
    }

    func area(at point: TrailPoint) -> TrailArea {
        if let area = areas.first(where: { $0.contains(point) }) { return area }
        if let index = outerIslets.firstIndex(where:{ $0.contains(point,inset:-0.5) }) { return areas[isletRegions[index]] }
        return areas.min(by: { simd_distance($0.center, point) < simd_distance($1.center, point) }) ?? areas[0]
    }

    func route(from origin: TrailPoint, to destination: TrailPoint, pastureLevel: Int = 0) -> [TrailPoint] {
        let route = regionRoute(from:origin,to:destination)
        var result: [TrailPoint] = [], start = origin
        let size = Self.pastureSize(pastureLevel)
        for end in route {
            let inside = inPasture(start,level:pastureLevel)
            if inside != inPasture(end,level:pastureLevel) {
                let outdoors = inside ? end : start
                let side: Float = outdoors.y > Self.ranchCenter.y ? 1 : -1
                let opening = Self.ranchCenter + [0,side*size.y]
                let approach = TrailPoint(0,side*1.2)
                result += inside ? [opening-approach,opening+approach] : [opening+approach,opening-approach]
            }
            result.append(end)
            start = end
        }
        return result
    }

    private func regionRoute(from origin: TrailPoint, to destination: TrailPoint) -> [TrailPoint] {
        // A bridge is a location between its two banks, including both sloped approaches.
        func ancestry(at point: TrailPoint) -> [Int] {
            let normal = PlanetSurface.normal(point)
            let bridge = crossings.first { $0.progress(on:normal) != nil }
            var current = bridge.map { -$0.area } ?? area(at:point).id
            var chain = [current]
            while current != 0, let span = crossings.first(where:{ $0.area == abs(current) }) {
                current = current > 0 ? -current : span.fromArea
                chain.append(current)
            }
            return chain
        }
        var from = ancestry(at:origin), to = ancestry(at:destination), common = 0
        while let last = from.last, last == to.last {
            common = last
            from.removeLast()
            to.removeLast()
        }
        let regions = from + [common] + to.reversed()
        var stops: [TrailPoint] = []
        for (a,b) in zip(regions,regions.dropFirst()) {
            guard let span = crossings.first(where:{ $0.area == -min(a,b) }) else { continue }
            let bank = max(a,b) == span.area ? span.end : span.start
            if simd_distance(stops.last ?? origin,bank) > 0.15 { stops.append(bank) }
        }
        return stops + [destination]
    }

    static func make(_ site: TrailSite) -> TrailMap {
        switch site {
        case .ranch:
            return TrailMap(site: site, name: String(localized: "Sporebell Ranch"),
                            areas: [.init(id: 0, name: String(localized: "Sporebell Ranch"), center: .zero, radius: [15, 12], height: 0, cost: 0)],
                            crossings: [], wildlife: [], markers: [], start: [0, 4.2])
        case .field(let habitat):
            return habitat.trail
        }
    }
}

extension Habitat {
    var trail: TrailMap { Self.trails[self]! }

    private var reaches: [String] {
        switch self {
        case .cave: [String(localized: "Foxglove Trail"), String(localized: "Lantern Shelf"), String(localized: "Opal Hollow"), String(localized: "Stillwater Brook"), String(localized: "Elderwood Rise")]
        case .forest: [String(localized: "Ammonite Beds"), String(localized: "The Old Tideline"), String(localized: "Cinnabar Steps"), String(localized: "Saltwind Shelf"), String(localized: "Crown of Coral")]
        case .yurt: [String(localized: "Hypha Hollow"), String(localized: "Velvet Gills"), String(localized: "Cloudcap Summit"), String(localized: "The Underfold"), String(localized: "Veilroot Shelf")]
        case .apartment: [String(localized: "Mirage Basin"), String(localized: "The Long Slipface"), String(localized: "Wind Harp Ridge"), String(localized: "Glass Sand"), String(localized: "Honeycomb Dunes")]
        case .yacht: [String(localized: "Lava Tongue"), String(localized: "Ashfall Rise"), String(localized: "Sulfur Crown"), String(localized: "Coalglass Shelf"), String(localized: "Red Fumarole")]
        case .space: [String(localized: "Duckweed Reach"), String(localized: "Heron Slough"), String(localized: "Candlebog"), String(localized: "Water Tupelo"), String(localized: "The Quiet Pool")]
        case .dream: [String(localized: "Lullaby Meadow"),String(localized: "Velvet Stair"),String(localized: "Daybreak Spire"),String(localized: "Pearl Orchard"),String(localized: "Starfall Balcony")]
        case .rift: [String(localized: "Echo Basin"),String(localized: "Ember Stair"),String(localized: "Amethyst Ridge"),String(localized: "Mirror Hollow"),String(localized: "Afterglow Reach")]
        case .saltern: [String(localized: "Ribbon Brine"),String(localized: "Crystal Raft"),String(localized: "Saltglass Sound"),String(localized: "Ruby Delta"),String(localized: "Chalk Rim")]
        case .tuft: [String(localized: "Fringe Meadow"),String(localized: "Thimble Hollow"),String(localized: "Velvet Fold"),String(localized: "Pom Orchard"),String(localized: "The Loose Hem")]
        }
    }

    private var ridgeSpecies: (MoldKind,MoldKind)? {
        switch self {
        case .cave: (.bacteria,.virus)
        case .forest: (.pimply,.hypno)
        case .yurt: (.sick,.rainbow)
        case .apartment: (.dead,.virus)
        case .yacht: (.sand,.slinky)
        case .space: (.magma,.samurai)
        case .dream: (.angel,.rainbow)
        case .rift: (.cryptid,.magma)
        case .saltern,.tuft: nil
        }
    }

    private static let trails = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.makeTrail()) })

    private func makeTrail() -> TrailMap {
        let spec: TrailSpec
        switch self {
        case .cave:
            spec = .init(String(localized: "Gloamwell Wood"), [String(localized: "Sporebell Glade"), String(localized: "Fern Falls"), String(localized: "The Buried Archive")],
                         [-29, -23], [28, -25], 1.8, -0.65,
                         [(.cave, .hopper, 0), (.sad, .burrow, 0), (.slime, .hopper, 0),
                          (.angry, .burrow, 1), (.rock, .hopper, 2)],
                         [
                            (String(localized: "Lanternkeeper’s slate"), String(localized: "When their lanterns went out, the old keepers followed the glowing mushrooms home.")),
                            (String(localized: "An invitation in stone"), String(localized: "The last invitation was delivered here. There’s a date engraved on it, but the year has been chipped away."))
                         ])
        case .forest:
            spec = .init(String(localized: "Sundried Reef"), [String(localized: "Ochre Wash"), String(localized: "The Bleached Fan"), String(localized: "Shellbone Mesa")],
                         [-37, -11], [17, -33], 2.4, 1.2,
                         [(.flower, .canopy, 0), (.olive, .burrow, 0), (.bee, .canopy, 1), (.crystal, .hopper, 2)],
                         [
                            (String(localized: "The high-water mark"), String(localized: "These little holes were homes for animals that filtered the tide. The shore is a thousand summers gone.")),
                            (String(localized: "Ripple stone"), String(localized: "The last waves left their ripples in the mud. You can still feel them with your thumb."))
                         ])
        case .yurt:
            spec = .init(String(localized: "Sporeveil Jungle"), [String(localized: "Gillshade Basin"), String(localized: "Shelfcap Pass"), String(localized: "The Spore Crown")],
                         [-22, -30], [36, -9], 4.0, 5.5,
                         [(.freckled, .hopper, 0), (.strawberry, .burrow, 0), (.cloud, .canopy, 1), (.storm, .hopper, 2)],
                         [
                            (String(localized: "The cap trail"), String(localized: "The pale ribs will carry your weight. Follow them up to the next cap.")),
                            (String(localized: "Spore print"), String(localized: "Someone laid a black leaf beneath this cap overnight. Its white print looks just like the river below."))
                         ])
        case .apartment:
            spec = .init(String(localized: "Saffron Dune Sea"), [String(localized: "The Palm Spring"), String(localized: "The Singing Dune"), String(localized: "Amber Erg")],
                         [-35, -15], [25, -30], 2.3, 4.0,
                         [(.coffee, .hopper, 0), (.aluminum, .burrow, 0), (.circuit, .canopy, 1), (.kite, .hopper, 2)],
                         [
                            (String(localized: "The spring gauge"), String(localized: "One blue thread runs through the whole sand sea. The palms mark where it comes up for air.")),
                            (String(localized: "Singing sand"), String(localized: "When the west face slips, the whole dune hums. You can hear it from the well."))
                         ])
        case .yacht:
            spec = .init(String(localized: "Cinderwake"), [String(localized: "Ember Landing"), String(localized: "Split Caldera"), String(localized: "Obsidian Gate")],
                         [-33, -22], [35, -13], 1.35, -0.1,
                         [(.water, .hopper, 0), (.coconut, .canopy, 0), (.orange, .canopy, 1), (.sand, .burrow, 2)],
                         [
                            (String(localized: "Cooling glass"), String(localized: "Keep to the black crust. The red seams are younger than your footprints.")),
                            (String(localized: "The fire diary"), String(localized: "A keeper marked the rim after every eruption. The oldest marks are halfway up the wall."))
                         ])
        case .space:
            spec = .init(String(localized: "Willowmire"), [String(localized: "Lanternfen"), String(localized: "The Cypress Knees"), String(localized: "Mothlight Marsh")],
                         [-35, -13], [20, -29], 2.2, -0.75,
                         [(.alien, .hopper, 0), (.astronaut, .hopper, 0), (.hologram, .canopy, 1), (.nuclear, .burrow, 2)],
                         [
                            (String(localized: "Knee-deep"), String(localized: "The knuckles in the mud belong to the big cypress across the channel. Its roots travel farther than it looks.")),
                            (String(localized: "A moss lantern"), String(localized: "A little green light followed our boat home. Tonight it is waiting on the same branch."))
                         ])
        case .saltern:
            spec = .init(name, [String(localized: "Mirror Pan"), String(localized: "Fanroot Bank"), String(localized: "The Red Waterline")],
                         [-32,-24],[31,-19],0.5,1.2,
                         [(.brineSkater,.hopper,0),(.saltcube,.burrow,0),(.scarletFan,.canopy,1),(.saltcube,.burrow,2)],
                         [(String(localized: "A keeper’s bootprint"), String(localized: "The water is only ankle-deep. Salt has grown around the laces someone left here.")),
                          (String(localized: "Red tide marks"), String(localized: "Each scarlet line on the trunk marks a summer when the brine dried up."))])
        case .tuft:
            spec = .init(name, [String(localized: "Bobbin Common"), String(localized: "Tasseltop Hill"), String(localized: "The Long Pile")],
                         [-33,-17],[27,-28],2.8,3.5,
                         [(.tassel,.hopper,0),(.pompom,.burrow,0),(.loopback,.canopy,1),(.pompom,.hopper,2)],
                         [(String(localized: "Against the nap"), String(localized: "Stroke the hill one way and it turns pink. Brush it back and a blue trail follows your hand.")),
                          (String(localized: "A snagged thread"), String(localized: "What looked like one long strand was a procession of tiny sleeping tails."))])
        case .dream:
            spec = .init(String(localized: "The Sleeping Court"), [String(localized: "Nightlight Causeway"), String(localized: "Glassgarden"), String(localized: "Empty Court")],
                         [-26, -31], [32, -19], 2.15, 3.6,
                         [(.glass, .canopy, 0), (.disaffected, .hopper, 1), (.glass, .burrow, 2)],
                         [
                            (String(localized: "The clock that waits"), String(localized: "It has missed thirteen dawns. Beyond Dream, the hands point toward a violet mountain.")),
                            (String(localized: "The missing court"), String(localized: "Nine were taken from this court. Their trail ends at the summit of the Broken Fold."))
                         ])
        case .rift:
            spec = .init(String(localized: "The Broken Fold"), [String(localized: "The Frayed Edge"), String(localized: "Mirror Scar"), String(localized: "Seamwatch Crown")],
                         [-29, -23], [25, -32], -0.4, 2.7,
                         [(.x, .canopy, 0), (.zombie, .burrow, 0), (.zombie, .burrow, 1), (.x, .hopper, 2)],
                         [
                            (String(localized: "Wrong-side footprint"), String(localized: "Every print leads away from the seam, except this one. Something turned around to close it.")),
                            (String(localized: "Guardians’ inscription"), String(localized: "Leave enough room for everyone. A world is easier to mend if you don’t all stand in the same place."))
                         ])
        }
        return spec.map(self)
    }

    private struct TrailSpec {
        let name: String
        let names: [String]
        let west: TrailPoint
        let east: TrailPoint
        let westHeight: Float
        let eastHeight: Float
        let species: [(MoldKind, WildBehavior, Int)]
        let lore: [(String, String)]

        init(_ name: String, _ names: [String], _ west: TrailPoint, _ east: TrailPoint,
             _ westHeight: Float, _ eastHeight: Float, _ species: [(MoldKind, WildBehavior, Int)],
             _ lore: [(String, String)]) {
            self.name = name
            self.names = names
            self.west = west
            self.east = east
            self.westHeight = westHeight
            self.eastHeight = eastHeight
            self.species = species
            self.lore = lore
        }

        func map(_ habitat: Habitat) -> TrailMap {
            let site: TrailSite = .field(habitat)
            let westHill = TrailPoint(min(-115,west.x*4.4),west.y*4.4)
            let rift = habitat == .rift
            let eastHill: TrailPoint = rift ? [0,-355] : [max(115,east.x*4.5),east.y*4.5]
            let eastRadius: TrailPoint = rift ? [65,62] : [45,46]
            let index = Habitat.allCases.firstIndex(of:habitat) ?? 0
            let reaches = habitat.reaches
            let skew = Float(index%3-1)*12
            let layout: [TrailArea] = [
                .init(id:0,name:names[0],center:[0,4],radius:[62,67],height:0,cost:0),
                .init(id:1,name:names[1],center:westHill,radius:[49,42],height:7+westHeight,cost:Int(habitat.sporePrice(117)),grade:[-0.06,-0.055]),
                .init(id:2,name:names[2],center:eastHill,radius:eastRadius,height:14+eastHeight,cost:Int(habitat.sporePrice(225)),grade:[0.07,-0.065]),
                .init(id:3,name:reaches[0],center:rift ? [66,-91] : [skew,-112],radius:[40,45],height:5,cost:0,grade:[0.025,-0.08]),
                .init(id:4,name:reaches[1],center:rift ? [-20,-153] : [skew-28,-217],radius:rift ? [48,40] : [52,45],height:16,cost:0,grade:[-0.04,-0.07]),
                .init(id:5,name:reaches[2],center:rift ? [0,-238] : [skew+22,-321],radius:rift ? [49,36] : [58,46],height:33,cost:0,grade:[0.07,-0.09]),
                .init(id:6,name:reaches[3],center:westHill+[-98,-49],radius:[46,45],height:15+westHeight,cost:0,grade:[-0.065,0.04]),
                .init(id:7,name:reaches[4],center:rift ? [114,-203] : eastHill + [100,-51],radius:[53,39],height:26+eastHeight,cost:0,grade:[0.085,-0.025])]
            let scale = TrailMap.planetScale
            var areas = layout.map { old in
                TrailArea(id:old.id, name:old.name, center:old.center*scale, radius:old.radius*scale,
                          height:0.52 + old.height*0.034, cost:old.cost, grade:old.grade*0.12,habitat:habitat)
            }
            let parents = rift ? [0,0,5,0,3,4,1,5] : [0,0,0,0,3,4,1,2]
            let crossings: [TrailCrossing] = areas.dropFirst().map { branch in
                let parent = areas[parents[branch.id]]
                let width = rift && branch.id == TrailMap.riftSummit ? 3.40
                    : min(2.55,1.52+min(parent.reliefScale,branch.reliefScale)*1.25)
                let axis = TrailCrossing(start:parent.center,end:branch.center,startHeight:0,endHeight:0,
                                         width:width,gateAt:0.5,area:branch.id)
                func landing(on bank: TrailArea, from center: Float, toward opposite: Float) -> TrailPoint {
                    var inside = center, outside = opposite
                    for _ in 0..<14 {
                        let t = (inside+outside)*0.5
                        if [-0.5,0,0.5].allSatisfy({ bank.contains(axis.point(at:t,offset:$0*width)) }) {
                            inside = t
                        } else { outside = t }
                    }
                    let inset = min(abs(inside-center)*0.5,0.65/axis.length)
                    return axis.point(at:inside+(center == 0 ? -inset : inset))
                }
                let start = landing(on:parent,from:0,toward:1)
                let end = landing(on:branch,from:1,toward:0)
                let length = simd_distance(PlanetSurface.point(start,0),PlanetSurface.point(end,0))
                return .init(start:start,end:end,startHeight:parent.elevation(at:start),endHeight:branch.elevation(at:end),
                             width:width,gateAt:min(0.55,1.6/length),area:branch.id,fromArea:parent.id,fungus:habitat == .yurt)
            }
            for span in crossings {
                for (id, point, h) in [(span.fromArea,span.start,span.startHeight),(span.area,span.end,span.endHeight)] {
                    areas[id].landings.append(.init(point:point,metric:PlanetSurface.metric(at:point,height:h),
                                                    height:h,halfWidth:span.width/2))
                }
            }
            var wildlife: [WildNest] = []
            let offsets: [TrailPoint] = [[-0.13,0.15],[0.18,0.22],[0.04,-0.33],[-0.57,-0.32],[0.52,0.34],[0.64,-0.24]]
            for area in areas {
                let district = [0,1,2,0,0,0,1,2][area.id]
                var pool = species.filter { $0.2 == district }
                if area.id >= 3 && habitat.ridgeSpecies != nil && !(rift && area.id == 3 && area.isCompact) {
                    pool += [(.slime,.hopper,district)]
                }
                var nests: [WildNest] = []
                for (i,offset) in offsets.enumerated() {
                    var (kind,behavior,_) = pool[i % pool.count]
                    let ridgeFind = i == offsets.count-1 && (area.id == 4 || area.id == 5)
                    if ridgeFind, let rare = habitat.ridgeSpecies {
                        kind = area.id == 4 ? rare.0 : rare.1
                        behavior = area.id == 4 ? .burrow : .hopper
                    }
                    if area.id == 3 && (i == 2 || i == 3) {
                        let finds = habitat.endemicSpecies
                        kind = finds[i-2]
                        behavior = i == 2 ? .hopper : .burrow
                    }
                    var position = area.center + offset*area.radius
                    if habitat == .rift && area.id == TrailMap.riftSummit {
                        let positions: [TrailPoint] = [[-3.6, 15.4], [3.0, 16.3], [-4.35, 16.8],
                                                        [4.05, 15.4], [-3.2, -0.7], [3.3, -0.4]]
                        position = area.center + positions[i]
                    }
                    if area.id == 0 && i == 0 { position = TrailMap.ranchCenter + [0.65,-6.6] }
                    nests.append(.init(id:"\(site.key).\(area.id).\(i)",site:site,kind:kind,behavior:behavior,area:area.id,position:position,
                                          requiresSurvey:habitat.ridgeSpecies == nil || (!ridgeFind && kind != .cryptid && kind != .magma)))
                }
                if area.isCompact {
                    var seen = Set<MoldKind>()
                    var selected = nests.filter { seen.insert($0.kind).inserted }
                    let capacity = max(2,Int((6*area.sceneryFraction).rounded()))
                    selected += nests.filter { nest in !selected.contains { $0.id == nest.id } }.prefix(max(0,capacity-selected.count))
                    let positions = area.foragingSpots(count:selected.count)
                    nests = zip(selected,positions).map { nest, position in
                        var relocated = nest
                        relocated.position = position
                        return relocated
                    }
                }
                wildlife += nests
            }
            let loreArea = habitat == .rift ? 1 : 2
            let markers = [
                TrailMarker(id: "\(site.key).note.0", area: 0, at: [3.1, -3.7], title: lore[0].0, passage: lore[0].1),
                TrailMarker(id: "\(site.key).note.1", area: loreArea, at: areas[loreArea].center + [1, -2], title: lore[1].0,
                            passage: lore[1].1 + "\n\n" + areas[habitat.secret.area].name + "\n" + habitat.secret.hint)
            ]
            let islets: [(Float,Float,Float,Float)] = rift ? [] : [(43,27,15,12),(-33,35,13,16),(13,46,14,14),(-64,5,17,15),
                (63,-78,25,14),(-50,-85,16,11),(35,-57,12,10)]
            var outer: [TrailArea] = [], regions: [Int] = []
            for (i,islet) in islets.enumerated() {
                let center = TrailPoint(islet.0,islet.1), n = PlanetSurface.normal(center)
                let host = areas.min { simd_distance_squared(PlanetSurface.normal($0.center),n) < simd_distance_squared(PlanetSurface.normal($1.center),n) }!
                let p = PlanetSurface.chart(n,near:host.center.y)
                outer.append(.init(id:8+i,name:host.name,center:p,radius:[islet.2,islet.3],height:0.46,cost:0,habitat:habitat))
                regions.append(host.id)
            }
            let beds = crossings.map(TrailBridgeBed.init)
            for i in areas.indices { areas[i].bridgeBeds = beds.filter { $0.overlaps(areas[i]) } }
            for i in outer.indices { outer[i].bridgeBeds = beds.filter { $0.overlaps(outer[i]) } }
            return .init(site: site, name: name, areas: areas, crossings: crossings, wildlife: wildlife, markers: markers,
                         start: TrailMap.ranchCenter + [0,1.35],outerIslets:outer,isletRegions:regions)
        }
    }
}

extension MoldKind {
    var wildHome: (habitat: Habitat, nest: WildNest)? {
        Self.wildHomes[self]
    }

    private static let wildHomes: [Self: (Habitat, WildNest)] = {
        var homes: [Self: (Habitat, WildNest)] = [:]
        for habitat in Habitat.allCases {
            for nest in habitat.trail.wildlife where homes[nest.kind] == nil { homes[nest.kind] = (habitat, nest) }
        }
        return homes
    }()
}

struct TrailPylon: Identifiable, Codable, Equatable {
    var id = UUID()
    let x: Float
    let z: Float
    var level: Int

    var point: TrailPoint { [x, z] }
    var radius: Float { 4.5 + Float(level) * 2.8 }
    var damage: Int { level * 2 }
    var cooldown: TimeInterval { 3.0 - Double(level - 1) * 0.45 }
}

struct ExpeditionSave: Codable {
    var gates: Set<String> = []
    var notes: Set<String> = []
    var restock: [String: Date] = [:]
    var pylons: [String: [TrailPylon]] = [:]
    var packedSentries: [UUID]?
    var catches: Int = 0
    var atRanch = false
    var pastures: [String:Int]?
    var planetCoordinates: Bool?
    var routes: Set<Habitat>?
    var net: [MoldKind]?
}

struct PlanetSecret {
    let name: String
    let kind: MoldKind
    let area: Int
    let offset, facing: TrailPoint
    let spores: Int
    let hint: String
    let stone, ground, light: UInt32
}

extension Habitat {
    var secret: PlanetSecret {
        switch self {
        case .cave: .init(name:String(localized: "The Bellroot Burrow"),kind:.bellwether,area:0,offset:[-0.70,0.30],facing:[1.00,0.05],spores:175,hint:String(localized: "Thick roots curl around a stone that sounds hollow."),stone:0x67534B,ground:0x657456,light:0xEFC56F)
        case .forest: .init(name:String(localized: "The Last Tidepool"),kind:.nautilus,area:3,offset:[0.10,-0.50],facing:[-0.72,0.70],spores:950,hint:String(localized: "A pale shell in the red rock shelters a patch of shade."),stone:0xAB6955,ground:0xCF9A79,light:0x88DDCF)
        case .yurt: .init(name:String(localized: "Inkcap Underlibrary"),kind:.inkveil,area:1,offset:[0.40,-0.10],facing:[0.86,-0.51],spores:3100,hint:String(localized: "Under a broad inkcap, a narrow crack stays dry even in the rain."),stone:0x625875,ground:0x71678A,light:0x7DDFD3)
        case .apartment: .init(name:String(localized: "The Buried Orrery"),kind:.hourglass,area:3,offset:[-0.70,0.30],facing:[1.00,-0.07],spores:6500,hint:String(localized: "Beyond the oasis, look low for brass caught in a split in the sandstone."),stone:0xAB7854,ground:0xD7AA73,light:0xABDFE4)
        case .yacht: .init(name:String(localized: "The Banked Kiln"),kind:.kilnheart,area:4,offset:[0.50,-0.60],facing:[-0.79,-0.62],spores:14000,hint:String(localized: "Away from the lava, an old vent still keeps an ember in the rock."),stone:0x4F4656,ground:0x705351,light:0xFF9355)
        case .space: .init(name:String(localized: "The Reedkeeper’s Hut"),kind:.reedpiper,area:2,offset:[0.40,-0.60],facing:[0.44,0.90],spores:24500,hint:String(localized: "Past the shallow pools, reeds lean over a gap in the stone."),stone:0x565547,ground:0x587265,light:0xCAF5A6)
        case .dream: .init(name:String(localized: "The Moon’s Attic"),kind:.pillowmoon,area:6,offset:[-0.10,-0.70],facing:[0.31,0.95],spores:39000,hint:String(localized: "Where the trail goes quiet, a chip of moon rests in the rock."),stone:0x827190,ground:0xAF95B3,light:0xFFDEAA)
        case .saltern: .init(name:String(localized: "The Salt Organ"),kind:.brinebell,area:5,offset:[0.60,-0.50],facing:[-0.46,0.89],spores:850,hint:String(localized: "On the far salt sheet, listen for a hollow note beneath the white blocks."),stone:0xC6CFD0,ground:0xDCDACF,light:0xE86676)
        case .tuft: .init(name:String(localized: "The Bobbin Nest"),kind:.spindle,area:0,offset:[0.60,-0.40],facing:[-0.57,-0.82],spores:2100,hint:String(localized: "Follow the loose yarn to a hollow spool."),stone:0x9D83B6,ground:0xBCA4CB,light:0xF5C478)
        case .rift: .init(name:String(localized: "The Other Side of Glass"),kind:.prismoth,area:7,offset:[-0.35,-0.50],facing:[0.28,0.96],spores:64000,hint:String(localized: "Far past the summit, two violet shards lean together over a seam in the glass."),stone:0x51446E,ground:0x756192,light:0x83F5E3)
        }
    }
}

struct HideawayEntrance {
    let area: Int
    let point: TrailPoint
    let facing: TrailPoint
    let metric: TrailPoint

    var yaw: Float { atan2(facing.x,facing.y) }
    var approach: TrailPoint { point+facing*1.10/metric }
    var back: TrailPoint { point-facing*0.98/metric }

    func canEnter(from player: TrailPoint) -> Bool {
        let offset = (player-point)*metric
        return simd_dot(offset,facing) >= 0.20 && simd_length_squared(offset) <= 1.55*1.55
    }

    func blocksThreshold(at center: TrailPoint, radius: Float) -> Bool {
        let axis = approach-point
        let t = max(0,min(1,simd_dot(center-point,axis)/simd_length_squared(axis)))
        return simd_distance(center,point+axis*t) < radius+0.48
    }

    func needsClearGround(at position: TrailPoint) -> Bool {
        simd_length_squared((position-point)*metric) < 1.5*1.5
            || simd_length_squared((position-approach)*metric) < 1.05*1.05
    }
}

extension TrailMap {
    var secretEntrance: HideawayEntrance? {
        guard case .field(let habitat) = site else { return nil }
        let secret = habitat.secret, area = areas[secret.area]
        let point = area.center+area.radius*secret.offset
        let facing = simd_normalize(secret.facing)
        return HideawayEntrance(area:area.id,point:point,facing:facing,
                                metric:PlanetSurface.metric(at:point,height:area.elevation(at:point)))
    }
}
