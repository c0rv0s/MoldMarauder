import Foundation
import simd

enum Disposition: String {
    case gentle = "Gentle", curious = "Curious", skittish = "Skittish", restless = "Restless"
    var name: String {
        switch self {
        case .gentle: String(localized: "Gentle")
        case .curious: String(localized: "Curious")
        case .skittish: String(localized: "Skittish")
        case .restless: String(localized: "Restless")
        }
    }
    var dodge: Double {
        switch self { case .gentle: 0.10; case .curious: 0.20; case .skittish: 0.53; case .restless: 0.38 }
    }
    var stride: Float {
        switch self { case .gentle: 0.76; case .curious: 1.0; case .skittish: 1.19; case .restless: 1.34 }
    }
}

extension MoldKind {
    var disposition: Disposition {
        switch entry.style {
        case .droop,.cloud,.cup,.shell,.drop,.sprout,.olive: .gentle
        case .wings,.antenna,.hologram,.glass,.freckles,.points: .skittish
        case .horns,.storm,.spring,.magma,.circuit,.stitch,.nuclear: .restless
        default: .curious
        }
    }
}

enum RanchBuilding: String, CaseIterable, Identifiable, Codable {
    case plot, trough, lodge
    var id: Self { self }
    var name: String {
        switch self { case .plot: String(localized: "Forage garden"); case .trough: String(localized: "Feed trough"); case .lodge: String(localized: "Sleeping lodge") }
    }
    var detail: String {
        switch self {
        case .plot: String(localized: "Grow clover for the herd. Larger beds yield more feed.")
        case .trough: String(localized: "A full trough keeps your molds ready to breed. Upgrades make a meal last longer.")
        case .lodge: String(localized: "A lodge lets fed molds breed. More beds calm the herd and make room for more eggs.")
        }
    }
    func cost(at level: Int) -> Int {
        switch self {
        case .plot: [12,95,440,1_100,2_800][level]
        case .trough: [12,125,550,1_350,3_300][level]
        case .lodge: [24,180,760,1_800,4_200][level]
        }
    }
    static let maxLevel = 5
    static func requiredPasture(for level: Int) -> Int { max(0, level - 3) }
    func lot(at level: Int) -> RanchLot {
        let tier = min(Self.maxLevel, max(0, level))
        let extensionWidth = Float(Self.requiredPasture(for: tier)) * 0.56
        let sizes: [TrailPoint]
        let offset, door: TrailPoint
        switch self {
        case .plot:
            sizes = [.zero, [1.08,1.52], [1.83,1.88], [2.64,2.22], [3.48,2.60], [4.38,2.96]]
            offset = [3.8+extensionWidth, -2.45]
            door = [-1,0]
        case .trough:
            sizes = [.zero, [1.36,0.82], [1.81,1.05], [2.23,1.36], [2.68,1.66], [3.22,1.92]]
            offset = [-4.55-extensionWidth, TrailMap.ranchRowDepth]
            door = [0,1]
        case .lodge:
            sizes = [.zero, [1.26,1.20], [2.05,1.54], [2.89,1.88], [3.76,2.28], [4.78,2.70]]
            offset = [3.91+extensionWidth, TrailMap.ranchRowDepth]
            door = [0,1]
        }
        let center = TrailMap.ranchCenter + offset, size = sizes[tier]
        return RanchLot(center: center, size: size, entrance: tier == 0 ? center : center + door*(size/2 + [0.50,0.50]))
    }
}

struct RanchLot {
    let center, size, entrance: TrailPoint

    func overlaps(_ point: TrailPoint, clearance: Float) -> Bool {
        guard size != .zero else { return false }
        let delta = abs(point - center) - size/2
        return simd_length_squared(simd_max(delta,.zero)) < clearance*clearance
    }
}

struct Homestead: Codable {
    var lastPastureTipLevel: Int?
    var buildings: [RanchBuilding:Int] = [:]
    var feed = 5
    var fedUntil: Date = .distantPast
    var harvestAt: Date?
    static let cloverGrowingTime: TimeInterval = 135
    func cloverGrowth(at date: Date) -> Float? {
        harvestAt.map { Float(min(1, max(0, 1 - $0.timeIntervalSince(date) / Self.cloverGrowingTime))) }
    }
    var delivered = 0
    var broods = 0
    var harvests = 0
    var meals = 0
    var stray: UUID?
    var inNet = false

    func level(_ b: RanchBuilding) -> Int { buildings[b,default:0] }
    func isTended(at time: Date) -> Bool { level(.lodge)>0 && level(.trough)>0 && fedUntil>time }
    static func cropYield(at level: Int) -> Int { 5+level*4 }
    static func mealMinutes(at level: Int) -> Int { 9+level*4 }
    var cropYield: Int { Self.cropYield(at: level(.plot)) }
    var beds: Int { 6+level(.lodge)*6 }
}

struct FlightGoal {
    let fare, deliveries, broods: Int
    let origin: Habitat

    static func route(to planet: Habitat) -> Self? {
        switch planet {
        case .cave: nil
        case .forest: Self(fare:510, deliveries:5, broods:2, origin:.cave)
        case .yurt: Self(fare:5_800, deliveries:9, broods:4, origin:.saltern)
        case .apartment: Self(fare:20_000, deliveries:13, broods:6, origin:.tuft)
        case .yacht: Self(fare:48_000, deliveries:16, broods:9, origin:.apartment)
        case .space: Self(fare:95_000, deliveries:19, broods:11, origin:.yacht)
        case .dream: Self(fare:173_000, deliveries:22, broods:13, origin:.space)
        case .rift: Self(fare:260_000, deliveries:26, broods:15, origin:.dream)
        case .saltern: Self(fare:2_000, deliveries:6, broods:3, origin:.forest)
        case .tuft: Self(fare:10_500, deliveries:10, broods:5, origin:.yurt)
        }
    }
}
