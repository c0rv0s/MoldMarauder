import Foundation
import Observation
import simd

struct RanchMold: Identifiable, Codable, Equatable {
    var id = UUID()
    let kind: MoldKind
    var hatchedAt: Date = .distantPast
    var island: Habitat?
    var home: Habitat { island ?? .cave }

    func juvenile(at date: Date) -> Bool { date.timeIntervalSince(hatchedAt) < 18 }
}

enum WormSize: Int, Equatable {
    case grub, juvenile, giant, colossal

    var health: Int { [3, 6, 10, 17][rawValue] }
    var baseSporeReward: Int { [30, 60, 100, 170][rawValue] }
    var appetite: Int { [2, 4, 7, 11][rawValue] }
    var scale: Float { [0.90, 1.20, 1.58, 2.05][rawValue] }
    var biteDelay: TimeInterval { [5.5, 5.0, 4.4, 3.9][rawValue] }
    var keeperBiteReach: Float { 0.78 + scale*0.50 }
}

struct RiftWorm: Identifiable, Equatable {
    let id = UUID()
    let site: TrailSite
    let size: WormSize
    var spawnedAt: Date
    var health: Int
    var nextBite: Date
    var meals = 0
    let tier: Int
    let maxHealth: Int

    init(site: TrailSite, size: WormSize, tier: Int, spawnedAt: Date, nextBite: Date) {
        self.site = site
        self.size = size
        self.tier = tier
        self.spawnedAt = spawnedAt
        self.nextBite = nextBite
        maxHealth = size.health + (size.health * tier + 6) / 12
        health = maxHealth
    }

    var pursuitSpeed: Float { 1.95 + 0.20 * Float(size.rawValue) + 0.12 * Float(tier) }
    var feedingInterval: TimeInterval { size.biteDelay / (1 + 0.04 * Double(tier)) }
    var activeDuration: TimeInterval { 69 + Double(size.appetite - 2) * 6 }
    var sporeReward: Int { size.baseSporeReward + 5 * meals }
}

struct Incubation: Identifiable, Codable {
    let id: UUID
    let kind: MoldKind
    var hatchAt: Date
    var island: Habitat?
    var parents: [UUID]?

    init(kind: MoldKind, hatchAt: Date, island: Habitat? = nil, parents: [UUID]? = nil) {
        id = UUID()
        self.kind = kind
        self.hatchAt = hatchAt
        self.island = island
        self.parents = parents
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try values.decode(MoldKind.self, forKey: .kind)
        hatchAt = try values.decode(Date.self, forKey: .hatchAt)
        island = try values.decodeIfPresent(Habitat.self, forKey: .island)
        parents = try values.decodeIfPresent([UUID].self, forKey: .parents)
    }

    func rushPrice(at date: Date) -> Int {
        Int(ceil(max(0, hatchAt.timeIntervalSince(date)) / 900))
    }
}

enum SporeExchange: Int, CaseIterable, Identifiable {
    case handful = 100, pouch = 500, sack = 1_500, crate = 5_000

    var id: Self { self }
    var spores: Int { rawValue }
    var diamonds: Int { spores / 50 }
}

enum OfflineHarvest: Int, Codable {
    case standard = 1, double = 2, fivefold = 5, tenfold = 10

    static let duration: TimeInterval = 3 * 3_600
    static var durationLabel: String {
        Duration.seconds(duration).formatted(.units(allowed: [.hours], width: .wide))
    }
    var rate: Double { Double(rawValue) / 100 }
    var nextUpgrade: (tier: Self, diamonds: Int)? {
        switch self {
        case .standard: (.double, 5)
        case .double: (.fivefold, 10)
        case .fivefold: (.tenfold, 20)
        case .tenfold: nil
        }
    }
}

enum RanchPurchase {
    case diamonds(Int)
    case spores(Int)
}

struct FaeriePod: Codable, Equatable, Identifiable {
    enum Reward: Codable, Equatable {
        case spores(Double)
        case diamonds(Int)
    }

    let id: UUID
    let catchSpores: Double
    let catchDiamond: Bool
    let reward: Reward

    init(catchSpores: Double, catchDiamond: Bool, percentile: Int) {
        id = UUID()
        self.catchSpores = catchSpores
        self.catchDiamond = catchDiamond
        switch percentile {
        case 0..<70: reward = .spores((catchSpores * 0.75).rounded())
        case 70..<90: reward = .spores(catchSpores * 2)
        case 90..<98: reward = .diamonds(5)
        default: reward = .diamonds(25)
        }
    }
}

enum RanchUpgrade: String, CaseIterable, Codable, Identifiable {
    case laser, sentry, incubator, spritz, deathRay
    case sporeMill

    var id: Self { self }
    var name: String {
        switch self {
        case .laser: String(localized: "Trail Zapper")
        case .sentry: String(localized: "Spore Sentry")
        case .incubator: String(localized: "Incubator")
        case .spritz: String(localized: "Growth Spritz")
        case .deathRay: String(localized: "Death Ray")
        case .sporeMill: String(localized: "Spore Mill")
        }
    }
    var detail: String {
        switch self {
        case .laser: String(localized: "Adds one damage and extra range to your handheld zap.")
        case .sentry: String(localized: "Unlocks deployable defenses. Upgrades make every sentry larger, stronger, and longer ranged.")
        case .incubator: String(localized: "Hatch nursery eggs faster.")
        case .spritz: String(localized: "Permanently increase each mold’s spore production.")
        case .deathRay: String(localized: "Clear every worm in your current location. Recharges in 90 seconds.")
        case .sporeMill: String(localized: "Mill the harvest from every resident for 12% more spores per level.")
        }
    }
    var maxLevel: Int { self == .deathRay ? 1 : 3 }
    func basePrice(at level: Int) -> Double {
        let base: Double
        switch self {
        case .laser: base = 130
        case .sentry: base = 115
        case .incubator: base = 240
        case .spritz: base = 380
        case .deathRay: base = 950
        case .sporeMill: base = 150
        }
        return base * pow(2.4, Double(level))
    }
}

enum RabbitStep: Equatable {
    case walk, find, home, garden, plant, trough, feed, lodge, findParent, nursery, hatching, farewell
}

enum RabbitTip: String, Codable, CaseIterable {
    case ship, worm, faerie, trailGate, sentry, stray, dream, rift, journal, harvest, workshop, deathRay, transfer, hideaway
}

struct RabbitProgress: Codable {
    var walked = false
    var settled = false
    var paired = false
    var finished = false
    var tips: Set<RabbitTip> = []
}

extension RabbitProgress {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        walked = try container.decode(Bool.self, forKey: .walked)
        settled = try container.decode(Bool.self, forKey: .settled)
        paired = try container.decode(Bool.self, forKey: .paired)
        finished = try container.decode(Bool.self, forKey: .finished)
        let savedTips = try container.decode([String].self, forKey: .tips)
        tips = Set(savedTips.compactMap(RabbitTip.init(rawValue:)))
    }
}

struct SecretFinds: Codable {
    var visited: Set<Habitat> = []
    var opened: Set<Habitat> = []
    var nextCatch: [Habitat:Date] = [:]
}

struct MoldDiscovery: Codable, Equatable {
    enum Source: String, Codable { case caught, hatched, starfall, arrived }
    let kind: MoldKind
    let source: Source
}

struct RanchNotice: Codable, Identifiable, Equatable {
    enum Event: Codable, Equatable {
        case lost(MoldKind, Habitat)
        case hatched(Int, Habitat)
    }
    var id = UUID()
    let event: Event
    var text: String {
        switch event {
        case let .lost(kind, _): String(localized: "\(kind.entry.name) was devoured by a worm.")
        case let .hatched(count, home):
            count == 1 ? String(localized: "One egg hatched on \(home.trail.name).")
                : String(localized: "\(count) eggs hatched on \(home.trail.name).")
        }
    }
}

struct RiftJourney: Codable {
    enum Passage: String, Codable {
        case seeking, returnRequired, finaleReady, hollow, kingFreed, complete
    }

    static let guardianCount = 9
    static let crystalPrice = 100
    static let sporeBonus = 20
    static let finalCheckpoint = 5

    var runID = UUID()
    var released: Set<Int> = []
    var passage = Passage.seeking
    var pendingVision = false
    var checkpoint = 0
    var challenge = false

    var bonusPercent: Int { released.count * Self.sporeBonus }
}

struct RanchSave: Codable {
    var notices: [RanchNotice]?
    var seenPairings: [Habitat:Set<MoldKind>]?
    var rabbit: RabbitProgress? = RabbitProgress()
    var secrets: SecretFinds?
    var spores: Double = 45
    var diamonds = 0
    var offlineHarvest: OfflineHarvest?
    var crystals = 0
    var molds = [RanchMold(kind: .slime), RanchMold(kind: .slime)]
    var discovered: Set<MoldKind> = [.slime]
    var pendingDiscoveries: [MoldDiscovery]?
    var habitat = Habitat.cave
    var level = 1
    var eggs: [Incubation] = []
    var upgrades: [RanchUpgrade: Int] = [:]
    var homesteads: [Habitat:Homestead]?
    var keeperHealth: Int?
    var wormsCleared = 0
    var faeries = 0
    var lastDailyFaeriePod: Date?
    var pendingFaeriePod: FaeriePod?
    var chapter = 0
    var announcedChapter: Int?
    var announcedFlight: Habitat?
    var riftJourney: RiftJourney?
    var guardians: Int?
    var godFreed: Bool?
    var sealed: Bool?
    var deathRayReady = Date.distantPast
    var lastUpdate = Date()
    var affection: [MoldKind: Int]?
    var keeper: KeeperAppearance?
    var expedition: ExpeditionSave?
    var purchaseToken: UUID?
    // Keep the original key for all delivered StoreKit transactions.
    var sporePurchases: Set<UInt64>?

    static func load(from data: Data) -> Self? {
        try? JSONDecoder().decode(SaveMigration.self, from: data).save
    }

    private struct SaveMigration: Decodable {
        let save: RanchSave
        private enum CodingKeys: String, CodingKey { case reinvestments }

        init(from decoder: Decoder) throws {
            var save = try RanchSave(from: decoder)
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let count = try container.decodeIfPresent(Int.self, forKey: .reinvestments) ?? 0
            if count > 0 && count <= Int.max / 5 {
                save.crystals -= min(save.crystals, 4 * count)
                let (balance, overflow) = save.diamonds.addingReportingOverflow(5 * count)
                if !overflow { save.diamonds = balance }
            }
            self.save = save
        }
    }

    mutating func migrateRift() {
        guard riftJourney == nil else { return }
        // Refund the obsolete Dream and Rift unlocks into the current run.
        let oldGuardians = min(8, max(0, guardians ?? 0))
        let refund = (0..<oldGuardians).reduce(godFreed == true ? 12 : 0) { $0 + 2 + $1 }
        crystals = crystals.addingReportingOverflow(refund).overflow ? Int.max : crystals + refund
        let retired = Set(molds.filter { $0.kind == .metaphase || $0.kind == .god }.map(\.id))
        molds.removeAll { retired.contains($0.id) }
        discovered.subtract([.metaphase, .god])
        pendingDiscoveries?.removeAll { $0.kind == .metaphase || $0.kind == .god }
        if let farms = homesteads {
            for (home, farm) in farms {
                if let stray = farm.stray, retired.contains(stray) {
                    homesteads?[home]?.stray = nil
                    homesteads?[home]?.inNet = false
                }
            }
        }
        expedition?.net?.removeAll { $0 == .metaphase || $0 == .god }
        if chapter > 5 {
            chapter = 5
            announcedChapter = nil
        }
        rabbit?.tips.subtract([.dream, .rift])
        guardians = nil
        godFreed = nil
        sealed = nil
        riftJourney = RiftJourney()
    }

    mutating func addPurchase(_ transaction: UInt64, reward: RanchPurchase) -> Bool {
        guard sporePurchases?.contains(transaction) != true else { return true }
        switch reward {
        case .diamonds(let amount):
            let (balance, overflow) = diamonds.addingReportingOverflow(amount)
            guard amount > 0, !overflow else { return false }
            diamonds = balance
        case .spores(let amount):
            guard amount > 0 else { return false }
            spores += Double(amount)
        }
        sporePurchases = (sporePurchases ?? []).union([transaction])
        return true
    }
}

struct RanchChapter {
    let title: String
    let text: String
    let objective: String
    let reward: Double

    static let chapters: [Self] = [
        .init(title: String(localized: "Little things grow"), text: String(localized: "The glowcaps are lit and the trails are open. Find a pair of wild molds to bring home to Sporebell Ranch."), objective: String(localized: "Bring 2 wild molds home"), reward: 85),
        .init(title: String(localized: "Something underneath"), text: String(localized: "The ground split and something with far too many segments crawled out. Get close and zap the worms, or build a sentry to cover the trail before they eat their fill."), objective: String(localized: "Drive off 2 worms"), reward: 160),
        .init(title: String(localized: "Unexpected company"), text: String(localized: "Your field catches are settling in. Bring compatible molds to the Nursery to hatch a species you can’t find outdoors."), objective: String(localized: "Discover 6 species"), reward: 250),
        .init(title: String(localized: "Beyond the reef"), text: String(localized: "Look past the reef for a white planet lined with scarlet trees. Raise a brood here and save the passage to Vermilion Saltern."), objective: String(localized: "Establish three planetary ranches"), reward: 650),
        .init(title: String(localized: "A visitor in your sleep"), text: String(localized: "A voice calls through the cracks. The Mold King asks you to find the Rift."), objective: String(localized: "Breed an Invisible Mold"), reward: 1_200),
        .init(title: String(localized: "Nine crystal prisons"), text: String(localized: "Climb Seamwatch Crown on the Broken Fold. Each time you complete the field guide and save 100 phase crystals, you can free one Guardian. The Rift leads back to the first planet."), objective: String(localized: "Free all nine Guardians"), reward: 1_800),
        .init(title: String(localized: "The Hollow"), text: String(localized: "Beyond the Rift, a crystal road leads through a hollow gas giant. The nine Guardians are ready to break the Mold King’s prison."), objective: String(localized: "Free the Mold King"), reward: 3_000)
    ]
}

@MainActor @Observable
final class RanchGame {
    nonisolated static let originalSaveKey = "ranch.v2"
    var offlineHarvest: OfflineHarvest { state.offlineHarvest ?? .standard }
    var offlineEarningsDescription: String {
        String(localized: "Your ranch saves automatically. While away, you earn spores at \(offlineHarvest.rate.formatted(.percent)) of the normal rate for up to \(OfflineHarvest.durationLabel).")
    }
    let saveKey: String
    private let defaults: UserDefaults
    private var sessionOpen = true
    var ownedOutfits: Set<KeeperOutfit> = []
    var keeperLook: KeeperAppearance {
        var look = state.keeper ?? KeeperAppearance()
        if let outfit = look.outfit, !ownedOutfits.contains(outfit) { look.outfit = nil }
        return look
    }

    private(set) var state: RanchSave
    private(set) var worms: [RiftWorm] = []
    private(set) var visibleRabbitTip: RabbitTip?
    private(set) var insideSecret: Habitat?
    private(set) var faerie = false
    private(set) var now: Date
    private(set) var message: String?
    private var messageUntil = Date.distantPast
    private var nextWave: Date
    private var residentSafeUntil = Date.distantPast
    private var nextFaerie: Date
    private var faerieUntil = Date.distantPast
    private var nextWildHatch = Date.distantPast
    private var nextScuffle = Date.distantPast
    private var lastStrayCheck: Date
    @ObservationIgnored private var hatchParents: [UUID:[UUID]] = [:]
    private var protectedUntil: Date = .distantPast
    private(set) var recentBonds: [MoldKind:Int] = [:]
    private var nextRest: Date = .distantPast
    private var nextSave: Date

    init(defaults: UserDefaults = .standard, now: Date = .now, saveKey: String = RanchGame.originalSaveKey, initialState: RanchSave? = nil) {
        self.defaults = defaults
        self.saveKey = saveKey
        var loaded = initialState ?? defaults.data(forKey: saveKey).flatMap(RanchSave.load(from:)) ?? RanchSave()
        if var expedition = loaded.expedition {
            if expedition.atRanch {
                loaded.habitat = .cave
                expedition.atRanch = false
            }
            if let old = expedition.pylons.removeValue(forKey:"ranch") {
                expedition.pylons[Habitat.cave.rawValue,default:[]] += old.map {
                    TrailPylon(id:$0.id,x:$0.x+TrailMap.ranchCenter.x,z:$0.z+39,level:$0.level)
                }
            }
            if expedition.planetCoordinates != true {
                expedition.pylons = expedition.pylons.mapValues { pylons in
                    pylons.map { TrailPylon(id:$0.id,x:$0.x*TrailMap.planetScale,z:$0.z*TrailMap.planetScale,level:$0.level) }
                }
                expedition.planetCoordinates = true
            }
            loaded.expedition = expedition
        }
        let hadOldRift = loaded.godFreed == true
        loaded.migrateRift()
        var progress = loaded.expedition ?? ExpeditionSave()
        progress.planetCoordinates = true
        if progress.routes == nil {
            progress.routes = Set(Habitat.allCases.filter { planet in
                switch planet {
                case .saltern, .tuft: return false
                case .dream: return loaded.chapter >= 5
                case .rift: return hadOldRift
                default: return loaded.level >= planet.level
                }
            })
            progress.routes?.insert(loaded.habitat)
        }
        let earned = (progress.routes ?? []).union([.cave])
        let contiguous = Habitat.flightChart.prefix(while: earned.contains)
        progress.routes = Set(contiguous)
        if !contiguous.contains(loaded.habitat) { loaded.habitat = contiguous.last ?? .cave }
        loaded.expedition = progress
        // Older builds recorded lessons only when their reply was tapped.
        var guide = loaded.rabbit ?? RabbitProgress(finished:loaded.keeper != nil)
        if loaded.wormsCleared > 0 { guide.tips.insert(.worm) }
        if loaded.faeries > 0 { guide.tips.insert(.faerie) }
        if !progress.gates.isEmpty { guide.tips.insert(.trailGate) }
        if progress.pylons.values.contains(where:{ !$0.isEmpty }) || progress.packedSentries?.isEmpty == false { guide.tips.insert(.sentry) }
        if (progress.routes?.count ?? 0) > 1 { guide.tips.insert(.ship) }
        if loaded.chapter > 0 { guide.tips.insert(.journal) }
        if loaded.secrets?.visited.isEmpty == false { guide.tips.insert(.hideaway) }
        if loaded.homesteads?.values.contains(where:{ $0.harvests > 0 }) == true { guide.tips.insert(.harvest) }
        loaded.rabbit = guide
        state = loaded
        nextWave = now.addingTimeInterval(12)
        nextFaerie = now.addingTimeInterval(90)
        lastStrayCheck = now
        nextScuffle = now.addingTimeInterval(90)
        nextSave = now.addingTimeInterval(8)
        self.now = now
        // Older saves may still have unregistered catches in the net.
        for kind in progress.net ?? [] {
            recordDiscovery(kind)
        }
        packDisplacedSentries()
        resume(at: now)
    }

    var income: Double {
        let loose = Set((state.homesteads ?? [:]).values.compactMap(\.stray))
        let base = state.molds.reduce(0.0) { $0 + (loose.contains($1.id) ? 0 : production(of:$1.kind)) }
        return base * (1 + Double(upgrade(.spritz))*0.15 + Double(upgrade(.sporeMill))*0.12
                        + Double(state.level-1)*0.035) * (1 + Double(riftJourney.bonusPercent) / 100)
    }
    var expedition: ExpeditionSave { state.expedition ?? ExpeditionSave() }
    var site: TrailSite { .field(state.habitat) }
    var residents: [RanchMold] {
        let habitat = state.habitat, stray = farm.stray
        return state.molds.filter { $0.home == habitat && $0.id != stray }
    }
    var localEggs: [Incubation] { state.eggs.filter { ($0.island ?? .cave) == state.habitat } }
    var pastureLevel: Int { expedition.pastures?[site.key] ?? 0 }
    private nonisolated static let pasturePrices = [75, 360, 840, 1_800, 3_600]
    nonisolated static var maxPastureLevel: Int { pasturePrices.count }
    static func pastureCapacity(at level: Int) -> Int? {
        pasturePrices.indices.contains(level) ? 6 + level * 6 : nil
    }
    var pastureCapacity: Int? { Self.pastureCapacity(at: pastureLevel) }
    private var furthestPlanet: Habitat { Habitat.flightChart.last(where: isUnlocked) ?? .cave }

    var pasturePrice: Int? {
        let prices = Self.pasturePrices
        return prices.indices.contains(pastureLevel) ? Int(furthestPlanet.sporePrice(Double(prices[pastureLevel]))) : nil
    }

    var needsPastureTip: Bool {
        guard let capacity = pastureCapacity, farm.lastPastureTipLevel != pastureLevel else { return false }
        return residents.count > capacity
    }

    func showPastureTip() {
        guard needsPastureTip else { return }
        let level = pastureLevel
        editFarm { $0.lastPastureTipLevel = level }
        announce(String(localized: "Your herd is growing! Expand the fence in Ranch buildings for more room."))
        save()
    }
    @discardableResult
    func expandPasture() -> Bool {
        guard let price = pasturePrice, spend(Double(price)) else { return false }
        let level = pastureLevel+1, key = site.key
        updateExpedition { progress in
            var levels = progress.pastures ?? [:]
            levels[key] = level
            progress.pastures = levels
        }
        announce(String(localized: "Pasture expanded on \(state.habitat.trail.name)"))
        save()
        return true
    }
    var activeWorms: [RiftWorm] { worms.filter { $0.site == site } }
    private var onRiftCrown = false
    private var canSpawnWorms: Bool { !onRiftCrown && !isInHollow && !learningRanch && insideSecret == nil }

    func setRiftCrown(_ occupied: Bool) {
        guard occupied != onRiftCrown else { return }
        onRiftCrown = occupied
        if occupied { worms.removeAll { $0.site == .field(.rift) } }
        else { nextWave = now.addingTimeInterval(12) }
    }
    var wormWarningSeconds: Int? {
        guard canSpawnWorms, activeWorms.isEmpty else { return nil }
        let seconds = Int(ceil(nextWave.timeIntervalSince(now)))
        return (1...3).contains(seconds) ? seconds : nil
    }

    private var encounterLevel: Int { max(state.level, 1 + 2 * state.habitat.routeIndex) + (riftJourney.challenge ? 4 : 0) }
    private var encounterTier: Int { min(9, (encounterLevel - 1) / 2) }

    private var waveSize: Int {
        guard state.wormsCleared >= 2 || encounterTier >= 2 else { return 1 }
        let arms = upgrade(.laser) + upgrade(.sentry) + 2 * upgrade(.deathRay)
        let armedWave = arms >= 5 ? 4 : (arms >= 2 ? 3 : 2)
        return max(armedWave, 2 + encounterTier / 2) + (riftJourney.challenge ? 1 : 0)
    }

    private func startWave(at date: Date) {
        let tier = encounterTier
        let lead: WormSize = switch encounterLevel {
        case 13...: .colossal
        case 8...: .giant
        case 4...: .juvenile
        default: .grub
        }
        let perSize = tier >= 5 ? 2 : 1
        for index in 0..<waveSize {
            let size = WormSize(rawValue: max(0, lead.rawValue - index / perSize)) ?? .grub
            let delay = 4.5 - 0.14 * Double(tier) + Double(index) * 0.85
            worms.append(RiftWorm(site: site, size: size, tier: tier, spawnedAt: date,
                                  nextBite: date.addingTimeInterval(delay)))
        }
    }

    private func restBetweenWaves() {
        if activeWorms.isEmpty {
            nextWave = now.addingTimeInterval(TimeInterval(max(12, 26 - 2 * waveSize - encounterTier / 3)))
        }
    }
    var pylonPrice: Int {
        let deployed = expedition.pylons.values.reduce(0) { $0 + $1.count }
        let owned = deployed + (expedition.packedSentries?.count ?? 0)
        let base = Double(36 + upgrade(.sentry) * 14)
        return Int(furthestPlanet.sporePrice(base * (1 + 0.25 * Double(owned))))
    }
    var zapRange: Float { 5.8 + Float(upgrade(.laser)) * 1.4 }

    var levelPrice: Double { furthestPlanet.sporePrice(90 * pow(1.56, Double(state.level - 1))) }
    var population: Int { state.molds.count }
    var chapter: RanchChapter? { RanchChapter.chapters.indices.contains(state.chapter) ? RanchChapter.chapters[state.chapter] : nil }
    var chapterProgress: (Int, Int) {
        switch state.chapter {
        case 0: ((state.homesteads ?? [:]).values.reduce(0) { $0+$1.delivered }, 2)
        case 1: (state.wormsCleared, 2)
        case 2: (state.discovered.filter { $0.isCore }.count, 6)
        case 3: (expedition.routes?.count ?? 1, 3)
        case 4: (state.discovered.contains(.invisible) ? 1 : 0, 1)
        case 5: (riftJourney.released.count, RiftJourney.guardianCount)
        case 6: (kingIsFree ? 1 : 0, 1)
        default: (1, 1)
        }
    }
    var canClaim: Bool { chapter != nil && chapterProgress.0 >= chapterProgress.1 }
    var unannouncedChapter: Int? {
        canClaim && state.announcedChapter != state.chapter ? state.chapter : nil
    }
    static let deathRayCooldown: TimeInterval = 90
    var deathRaySeconds: Int { max(0, Int(ceil(state.deathRayReady.timeIntervalSince(now)))) }

    func tapResident(_ id: UUID) -> Int? {
        guard sessionOpen, farm.stray != id,
              let mold = state.molds.first(where: { $0.id == id && $0.home == state.habitat }) else { return nil }
        let spores = mold.kind.entry.tapSpores
        state.spores += Double(spores)
        save()
        return spores
    }

    func bondLevel(_ kind: MoldKind) -> Int { (state.affection?[kind] ?? 0) / 12 }

    func production(of kind: MoldKind) -> Double {
        kind.entry.production * (1 + Double(bondLevel(kind)) * 0.15)
    }

    func upgrade(_ type: RanchUpgrade) -> Int { state.upgrades[type, default: 0] }

    func resume(at date: Date = .now) {
        let elapsed = max(0, date.timeIntervalSince(state.lastUpdate))
        var earned = 0.0
        if elapsed > 2 {
            earned = min(elapsed, OfflineHarvest.duration) * income * offlineHarvest.rate
            state.spores += earned
            nextWave = date.addingTimeInterval(12)
        }
        if elapsed > 5 { lastStrayCheck = date }
        now = date
        state.lastUpdate = date
        hatchFinished(summarize:true)
        if elapsed >= 60 && earned >= 1 {
            announce(String(localized: "+\(earned.rounded(.down).formatted(.number.precision(.fractionLength(0)))) spores while away"), at: date)
        }
        save()
    }

    func saveKeeper(_ look: KeeperAppearance, at date: Date = .now) {
        if state.keeper == nil {
            nextWave = date.addingTimeInterval(12)
            nextFaerie = date.addingTimeInterval(90)
        }
        state.keeper = look
        save()
    }

    func save() {
        if sessionOpen, let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: saveKey) }
    }

    func purchaseToken() -> UUID? {
        if let token = state.purchaseToken { return token }
        var updated = state
        updated.purchaseToken = UUID()
        return persistPurchaseState(updated) ? updated.purchaseToken : nil
    }

    func creditPurchase(_ transaction: UInt64, reward: RanchPurchase) -> Bool {
        var updated = state
        guard updated.addPurchase(transaction, reward: reward), persistPurchaseState(updated) else { return false }
        switch reward {
        case .diamonds(let amount): announce(String(localized: "\(amount) diamonds added to your ranch."), at: .now)
        case .spores(let amount): announce(String(localized: "+\(amount) spores purchased"), at: .now)
        }
        return true
    }

    @discardableResult
    func buyOfflineUpgrade(to tier: OfflineHarvest) -> Bool {
        guard let offer = offlineHarvest.nextUpgrade, offer.tier == tier,
              state.diamonds >= offer.diamonds else { return false }
        var updated = state
        updated.diamonds -= offer.diamonds
        updated.offlineHarvest = tier
        return persistPurchaseState(updated)
    }

    @discardableResult
    func exchangeDiamonds(for offer: SporeExchange) -> Bool {
        guard sessionOpen, state.diamonds >= offer.diamonds else { return false }
        state.diamonds -= offer.diamonds
        state.spores += Double(offer.spores)
        save()
        return true
    }

    private func persistPurchaseState(_ updated: RanchSave) -> Bool {
        guard sessionOpen, let data = try? JSONEncoder().encode(updated) else { return false }
        defaults.set(data, forKey: saveKey)
        state = updated
        return true
    }

    func endSession() {
        save()
        sessionOpen = false
    }

    func tick(at date: Date = .now, encountersActive: Bool = true) {
        let elapsed = max(0, date.timeIntervalSince(state.lastUpdate))
        now = date
        state.lastUpdate = date
        state.spores += elapsed * income
        hatchFinished()
        if encountersActive && insideSecret == nil {
            let hadWorms = !activeWorms.isEmpty
            worms.removeAll {
                date.timeIntervalSince($0.spawnedAt) > $0.activeDuration
                    || ($0.meals > 0 && date.timeIntervalSince($0.nextBite) > 22)
            }
            if hadWorms { restBetweenWaves() }
            if canSpawnWorms, date >= nextWave, activeWorms.isEmpty { startWave(at: date) }
        } else {
            nextWave.addTimeInterval(elapsed)
            for i in worms.indices {
                worms[i].spawnedAt.addTimeInterval(elapsed)
                worms[i].nextBite.addTimeInterval(elapsed)
            }
        }
        if faerie && date >= faerieUntil { faerie = false }
        if date >= nextFaerie {
            nextFaerie = date.addingTimeInterval(110)
            faerie = true
            faerieUntil = date.addingTimeInterval(23)
        }
        if message != nil && date >= messageUntil { message = nil }
        if elapsed > 5 {
            lastStrayCheck = date
        } else if date.timeIntervalSince(lastStrayCheck) >= strayCheckInterval {
            lastStrayCheck = date
            checkFence()
        }
        if date >= nextSave {
            save()
            nextSave = date.addingTimeInterval(8)
        }
    }

    @discardableResult
    func hitWorm(_ id: UUID, damage: Int? = nil) -> Bool {
        guard let index = worms.firstIndex(where: { $0.id == id && $0.site == site }) else { return false }
        if damage == nil { dismissRabbitTip(.worm) }
        worms[index].health -= damage ?? (1 + upgrade(.laser))
        guard worms[index].health <= 0 else { return false }
        let defeated = worms.remove(at: index)
        rewardWorms([defeated])
        return true
    }

    func fireDeathRay() {
        guard upgrade(.deathRay) > 0, deathRaySeconds == 0 else { return }
        let defeated = activeWorms
        guard !defeated.isEmpty else { return }
        worms.removeAll { $0.site == site }
        state.deathRayReady = now.addingTimeInterval(Self.deathRayCooldown)
        rewardWorms(defeated)
    }

    private func rewardWorms(_ defeated: [RiftWorm]) {
        let count = defeated.count
        let spores = defeated.reduce(0) { $0 + $1.sporeReward }
        let previous = state.wormsCleared
        state.wormsCleared += count
        restBetweenWaves()
        state.spores += Double(spores)
        let bonus = state.wormsCleared / 4 - previous / 4
        state.diamonds += bonus
        let message = count == 1
            ? String(localized: "Worm repelled! +\(spores) spores")
            : String(localized: "\(count) worms repelled! +\(spores) spores")
        if bonus == 0 {
            announce(message)
        } else {
            let diamonds = bonus == 1 ? String(localized: "+1 diamond") : String(localized: "+\(bonus) diamonds")
            announce(message + " · " + diamonds)
        }
        save()
    }

    @discardableResult
    func captureFaerie(roll: () -> Int = { Int.random(in: 0..<100) }) -> Double? {
        guard sessionOpen, faerie, state.pendingFaeriePod == nil else { return nil }
        let spores = max(45, income * 15).rounded(.up)
        faerie = false
        state.faeries += 1
        let bonus = state.faeries.isMultiple(of: 3)
        if bonus { state.diamonds += 1 }
        state.spores += spores
        let firstToday = state.lastDailyFaeriePod.map {
            now > $0 && !Calendar.current.isDate($0, inSameDayAs: now)
        } ?? true
        if firstToday || roll() < 3 {
            state.pendingFaeriePod = FaeriePod(catchSpores: spores, catchDiamond: bonus, percentile: roll())
            if firstToday { state.lastDailyFaeriePod = now }
        }
        let message = String(localized: "Faerie caught! +\(Int(spores)) spores")
        announce(bonus ? message + " · " + String(localized: "+1 diamond") : message)
        save()
        return spores
    }

    func openFaeriePod(_ id: UUID) -> Bool {
        guard sessionOpen, let pod = state.pendingFaeriePod, pod.id == id else { return false }
        switch pod.reward {
        case .spores(let amount): state.spores += amount
        case .diamonds(let amount): state.diamonds += amount
        }
        state.pendingFaeriePod = nil
        save()
        return true
    }

    func raiseLevel() {
        guard spend(levelPrice) else { return }
        state.level += 1
        announce(String(localized: "Ranch level \(state.level) · improved resident production"))
        save()
    }

    func upgradePrice(_ item: RanchUpgrade) -> Double {
        furthestPlanet.sporePrice(item.basePrice(at: upgrade(item)))
    }

    func purchase(_ item: RanchUpgrade) {
        let level = upgrade(item)
        guard level < item.maxLevel, spend(upgradePrice(item)) else { return }
        state.upgrades[item] = level + 1
        if item == .sentry {
            updateExpedition { progress in
                for key in Array(progress.pylons.keys) {
                    for index in progress.pylons[key, default: []].indices {
                        progress.pylons[key]?[index].level = level + 1
                    }
                }
            }
        }
        announce(String(localized: "\(item.name) upgraded"))
        save()
    }

    func isUnlocked(_ habitat: Habitat) -> Bool {
        expedition.routes?.contains(habitat) == true
    }

    var nextPlanet: Habitat? { Habitat.flightChart.first { !isUnlocked($0) } }

    var readyDestination: Habitat? { nextPlanet.flatMap { routeReady($0) ? $0 : nil } }

    func markFlightAnnounced(_ destination: Habitat) -> Bool {
        guard destination == readyDestination, state.announcedFlight != destination else { return false }
        state.announcedFlight = destination
        save()
        return true
    }

    func fare(to habitat: Habitat) -> Int {
        guard !isUnlocked(habitat) else { return 0 }
        return FlightGoal.route(to:habitat)?.fare ?? 0
    }

    func travel(to habitat: Habitat) {
        guard habitat != state.habitat else { return }
        if !isUnlocked(habitat) {
            guard routeReady(habitat), spend(Double(fare(to:habitat))) else { return }
            updateExpedition { $0.routes?.insert(habitat) }
        }
        deliverCatch()
        leaveSecret()
        if rabbit.paired && !rabbit.finished { state.rabbit?.finished = true }
        recentBonds.removeAll()
        state.habitat = habitat
        setRiftCrown(false)
        packDisplacedSentries()
        lastStrayCheck = now
        hatchParents.removeAll()
        nextWave = now.addingTimeInterval(25)
        save()
    }

    func unlock(_ crossing: TrailCrossing, in map: TrailMap) {
        guard map.site == site, let area = map.areas.first(where: { $0.id == crossing.area }) else { return }
        let id = map.gateID(area.id)
        guard area.cost > 0, map.access(to:crossing.fromArea,gates:expedition.gates), !expedition.gates.contains(id) else { return }
        guard spend(Double(area.cost)) else { announce(String(localized: "This trail needs \(area.cost) spores to open.")); return }
        updateExpedition { $0.gates.insert(id) }
        announce(String(localized: "\(area.name) is open"))
        save()
    }

    func isAvailable(_ nest: WildNest) -> Bool {
        if nest.id.hasPrefix("stray.") { return nest.id == strayNest?.id }
        return (expedition.restock[nest.id] ?? .distantPast) <= now
    }

    @discardableResult
    func catchMold(_ nest: WildNest) -> Bool {
        guard site == nest.site, isAvailable(nest),
              state.habitat.trail.access(to:nest.area,gates:expedition.gates) else { return false }
        if nest.id == strayNest?.id {
            editFarm { $0.inNet = true }
            announce(String(localized: "Runaway found"))
            save()
            return true
        }
        updateExpedition { $0.restock[nest.id] = now.addingTimeInterval(100) }
        announce(String(localized: "Caught \(nest.kind.entry.name)"))
        netCatch(nest.kind)
        save()
        return true
    }

    private func netCatch(_ kind: MoldKind) {
        updateExpedition {
            $0.net = ($0.net ?? []) + [kind]
            $0.catches += 1
        }
        recordDiscovery(kind, source: .caught)
    }

    func acknowledgeDiscovery(_ discovery: MoldDiscovery) {
        guard nextDiscovery == discovery else { return }
        state.pendingDiscoveries?.removeFirst()
        save()
    }

    var starfallReady: Bool { state.pendingDiscoveries?.first?.source == .starfall }
    var nextDiscovery: MoldDiscovery? { starfallReady ? nil : state.pendingDiscoveries?.first }

    func landStarMold() -> RanchMold? {
        guard starfallReady else { return nil }
        state.pendingDiscoveries?.removeFirst()
        guard state.discovered.insert(.star).inserted else {
            save()
            return nil
        }
        let star = RanchMold(kind: .star, hatchedAt: now, island: state.habitat)
        state.molds.append(star)
        state.pendingDiscoveries?.insert(MoldDiscovery(kind: .star, source: .arrived), at: 0)
        save()
        return star
    }

    @discardableResult
    func deliverCatch() -> [RanchMold] {
        let net = expedition.net ?? [], returning = farm.inNet
        guard !net.isEmpty || returning else { return [] }
        let runaway = returning ? state.molds.first { $0.id == farm.stray } : nil
        updateExpedition { $0.net = [] }
        editFarm {
            $0.delivered += net.count
            if returning { $0.stray = nil; $0.inNet = false }
        }
        var arrivals = net.map { addMold($0,hatchedAt:.distantPast) }
        if let runaway { arrivals.append(runaway) }
        if learningRanch, state.rabbit?.settled == false, !net.isEmpty {
            state.rabbit?.settled = true
            state.spores += 24
        }
        if net.count + (returning ? 1 : 0) > 1 { announce(String(localized: "The herd is home · \(net.count + (returning ? 1 : 0)) settled in")) }
        else if returning { announce(String(localized: "Your runaway is back in the pasture")) }
        save()
        return arrivals
    }

    static let trailMarkerReward = 30

    @discardableResult
    func read(_ marker: TrailMarker) -> Bool {
        guard canReadTrailNotes, !expedition.notes.contains(marker.id) else { return false }
        updateExpedition { $0.notes.insert(marker.id) }
        state.spores += Double(Self.trailMarkerReward)
        save()
        return true
    }

    func pylons(at site: TrailSite) -> [TrailPylon] { expedition.pylons[site.key, default: []] }

    private var builtLots: [RanchLot] {
        let home = farm
        return [TrailMap.nurseryLot] + RanchBuilding.allCases.compactMap { building in
            let level = home.level(building)
            return level > 0 ? building.lot(at: level) : nil
        }
    }

    private func packDisplacedSentries() {
        let placed = pylons(at: site)
        guard !placed.isEmpty else { return }
        let lots = builtLots, key = site.key
        let displaced = placed.filter { sentry in
            lots.contains { $0.overlaps(sentry.point, clearance: 0.35) }
                || (site == .field(.rift) && Habitat.rift.trail.height(at: sentry.point, gates: expedition.gates) == nil)
        }.map(\.id)
        guard !displaced.isEmpty else { return }
        let ids = Set(displaced)
        updateExpedition {
            $0.pylons[key]?.removeAll { ids.contains($0.id) }
            let packed = $0.packedSentries ?? []
            $0.packedSentries = packed + displaced.filter { !packed.contains($0) }
        }
    }

    func placementIssue(at point: TrailPoint, in map: TrailMap, packed id: UUID?) -> String? {
        guard map.site == site, upgrade(.sentry) > 0, map.height(at:point,gates:expedition.gates) != nil else {
            return String(localized: "Choose open ground.")
        }
        if builtLots.contains(where: { $0.overlaps(point, clearance: 0.65) }) { return String(localized: "Choose clear ground.") }
        if pylons(at:site).contains(where:{ simd_distance($0.point,point) < 4 }) { return String(localized: "Leave more room between sentries.") }
        if let id {
            if expedition.packedSentries?.contains(id) != true { return String(localized: "This sentry is no longer packed.") }
        } else if state.spores < Double(pylonPrice) { return String(localized: "A new sentry costs \(pylonPrice) spores.") }
        return nil
    }

    @discardableResult
    func deployPylon(at point: TrailPoint, in map: TrailMap, packed id: UUID? = nil) -> Bool {
        if let issue = placementIssue(at:point,in:map,packed:id) { announce(issue); return false }
        if id == nil && !spend(Double(pylonPrice)) { return false }
        let pylon = TrailPylon(id:id ?? UUID(),x:point.x,z:point.y,level:upgrade(.sentry))
        updateExpedition {
            if let id { $0.packedSentries?.removeAll { $0 == id } }
            $0.pylons[map.site.key,default:[]].append(pylon)
        }
        announce(String(localized: "Sentry deployed"))
        save()
        return true
    }

    func packSentry(_ id: UUID) -> Bool {
        let key = site.key
        guard pylons(at:site).contains(where:{ $0.id == id }) else { return false }
        updateExpedition {
            $0.pylons[key]?.removeAll { $0.id == id }
            $0.packedSentries = ($0.packedSentries ?? []) + [id]
        }
        save()
        return true
    }

    func delayWorm(_ id: UUID) {
        worms.removeAll { $0.id == id }
        if activeWorms.isEmpty { nextWave = now.addingTimeInterval(5) }
    }

    var wormPreyKinds: Set<MoldKind> {
        guard now >= residentSafeUntil, residents.count > 1 else { return [] }
        var seen: Set<MoldKind> = []
        var duplicates: Set<MoldKind> = []
        for mold in state.molds where mold.kind.isCore {
            if !seen.insert(mold.kind).inserted { duplicates.insert(mold.kind) }
        }
        return duplicates
    }

    @discardableResult
    func feedWorm(_ id: UUID, nest: WildNest? = nil, resident: UUID? = nil) -> Bool {
        guard let index = worms.firstIndex(where: { $0.id == id && $0.site == site && $0.nextBite <= now }) else {
            return false
        }
        if let nest, !nest.id.hasPrefix("stray."), nest.site == site, isAvailable(nest),
           state.habitat.trail.access(to:nest.area,gates:expedition.gates) {
            updateExpedition { $0.restock[nest.id] = now.addingTimeInterval(78) }
        } else if let resident,
                  let target = state.molds.firstIndex(where: { $0.id == resident }),
                  state.molds[target].home == state.habitat, wormPreyKinds.contains(state.molds[target].kind) {
            let lost = state.molds.remove(at: target)
            queueNotice(.lost(lost.kind,lost.home))
            residentSafeUntil = now.addingTimeInterval(90)
        } else {
            return false
        }
        worms[index].meals += 1
        if worms[index].meals >= worms[index].size.appetite {
            worms.remove(at: index)
            restBetweenWaves()
            announce(String(localized: "The worm ate its fill and burrowed away."))
        } else {
            worms[index].nextBite = now.addingTimeInterval(worms[index].feedingInterval)
        }
        save()
        return true
    }

    private func updateExpedition(_ change: (inout ExpeditionSave) -> Void) {
        var progress = expedition
        change(&progress)
        state.expedition = progress
    }

    func canBreed(_ kind: MoldKind) -> Bool {
        kind.wildHome?.nest.requiresSurvey != true || state.discovered.contains(kind)
    }

    var cloverReady: Bool { farm.harvestAt.map { $0 <= now } == true }
    var herdHungry: Bool {
        let home = farm
        return home.level(.trough) > 0 && home.fedUntil <= now
            && state.molds.contains { $0.home == state.habitat && $0.id != home.stray }
    }

    var unseenPairings: [MoldKind] {
        let home = farm
        guard home.isTended(at:now), localEggs.count < home.level(.lodge) else { return [] }
        let parents = localNurseryKinds
        let seen = state.seenPairings?[state.habitat] ?? []
        return MoldSpecies.nurseryRecipes.compactMap { entry in
            guard !seen.contains(entry.kind), entry.parents.allSatisfy(parents.contains),
                  canBreed(entry.kind), state.spores >= breedingPrice(entry.kind) else { return nil }
            return entry.kind
        }
    }

    func acknowledgePairings(_ kinds: [MoldKind]) {
        guard !kinds.isEmpty else { return }
        var seen = state.seenPairings ?? [:]
        guard !Set(kinds).isSubset(of:seen[state.habitat] ?? []) else { return }
        seen[state.habitat,default:[]].formUnion(kinds)
        state.seenPairings = seen
        save()
    }

    private var localNurseryKinds: Set<MoldKind> { Set(residents.map(\.kind)) }

    func availableParents(for kind: MoldKind) -> Bool {
        kind.entry.parents.allSatisfy(localNurseryKinds.contains)
    }

    func nurseryRecipes(highlighting new: Set<MoldKind>) -> [MoldSpecies] {
        var local = Set<MoldKind>(), owned = Set<MoldKind>()
        for mold in state.molds where farm(on:mold.home).stray != mold.id {
            owned.insert(mold.kind)
            if mold.home == state.habitat { local.insert(mold.kind) }
        }
        var fresh = [MoldSpecies](), ready = [MoldSpecies](), transferable = [MoldSpecies](), missing = [MoldSpecies]()
        for recipe in MoldSpecies.nurseryRecipes where canBreed(recipe.kind) {
            if recipe.parents.allSatisfy(local.contains) {
                if new.contains(recipe.kind) { fresh.append(recipe) } else { ready.append(recipe) }
            } else if recipe.parents.allSatisfy(owned.contains) {
                transferable.append(recipe)
            } else {
                missing.append(recipe)
            }
        }
        return fresh + ready + transferable + missing
    }

    func breedingPrice(_ kind: MoldKind) -> Double { furthestPlanet.sporePrice(Double(8 + kind.entry.parents.count*6)) }

    func canIncubate(_ kind: MoldKind) -> Bool {
        canBreed(kind) && !kind.entry.parents.isEmpty && availableParents(for: kind) && farm.isTended(at:now) && localEggs.count < farm.level(.lodge)
            && state.spores >= breedingPrice(kind)
    }

    func incubate(_ kind: MoldKind) {
        guard canIncubate(kind), spend(breedingPrice(kind)) else { return }
        let firstPair = learningRanch && !rabbit.paired && state.habitat == .cave
        let seconds = incubationTime(for: kind)
        if firstPair { state.rabbit?.paired = true }
        state.eggs.append(Incubation(kind: kind, hatchAt: now.addingTimeInterval(seconds),island:state.habitat))
        announce(state.discovered.contains(kind) ? String(localized: "\(kind.entry.name) egg is warming up") : String(localized: "Mystery egg is warming up"))
        save()
    }

    @discardableResult
    func rushHatch(_ id: UUID, upTo quotedPrice: Int) -> Bool {
        guard sessionOpen,
              let index = state.eggs.firstIndex(where: { $0.id == id && ($0.island ?? .cave) == state.habitat })
        else { return false }
        let price = state.eggs[index].rushPrice(at: now)
        guard price > 0, price <= quotedPrice, state.diamonds >= price else { return false }
        state.diamonds -= price
        state.eggs[index].hatchAt = now
        hatchFinished()
        return true
    }

    func adoptionPrice(_ kind: MoldKind) -> Int {
        Int(furthestPlanet.sporePrice(Double(35 + kind.rawValue * 12)))
    }

    func adopt(_ kind: MoldKind) {
        guard MoldKind.starters.contains(kind), state.discovered.contains(kind), spend(Double(adoptionPrice(kind))) else { return }
        addMold(kind)
        save()
    }

    func bump(_ first: RanchMold, _ second: RanchMold, roll: Double = .random(in:0..<1)) -> MoldKind? {
        guard !learningRanch, farm.isTended(at:now), localEggs.count < farm.level(.lodge), now >= nextWildHatch,
              first.id != second.id, !first.juvenile(at:now), !second.juvenile(at:now),
              roll < (state.molds.count < 10 ? 0.095 : 0.045) else { return nil }
        let match = Set([first.kind, second.kind])
        let adults = Set(residents.filter { !$0.juvenile(at:now) }.map(\.kind))
        let options = MoldSpecies.catalog.filter {
            canBreed($0.kind) && !$0.parents.isEmpty && match.isSubset(of: Set($0.parents)) && $0.parents.allSatisfy(adults.contains)
        }
        let discoveries = options.filter { !state.discovered.contains($0.kind) }
        guard let baby = discoveries.randomElement()?.kind ?? options.randomElement()?.kind
            ?? (first.kind == second.kind && !first.kind.isSecret ? first.kind : nil) else { return nil }
        nextWildHatch = now.addingTimeInterval(210)
        let seconds = min(300, broodTime(for: baby))
        state.eggs.append(Incubation(kind:baby,hatchAt:now.addingTimeInterval(seconds),island:state.habitat,
                                     parents:[first.id,second.id]))
        announce(String(localized: "Two residents nested · An egg is in the nursery"))
        save()
        return baby
    }

    enum Scuffle { case fight, exploded(UUID) }

    var scuffleChance: Double {
        let home = farm, count = residents.count
        let hunger = home.fedUntil <= now ? 0.16 : 0.0
        let crowding = Double(min(7, overcrowding(count))) * 0.025
        let missingBeds = pastureCapacity == nil ? 0 : Double(min(6,max(0,count-home.beds))) * 0.02
        let care = Double(home.level(.trough)+home.level(.lodge)+home.level(.plot))*0.007
        return max(0.012,0.055+hunger+crowding+missingBeds-care)
    }

    func scuffle(_ first: RanchMold, _ second: RanchMold, roll: Double = .random(in: 0..<1)) -> Scuffle? {
        guard !learningRanch, now >= nextScuffle, first.id != second.id,
              !first.juvenile(at:now), !second.juvenile(at:now) else { return nil }
        let chance = scuffleChance, herd = residents
        guard roll < chance, herd.contains(where: { $0.id == first.id }),
              herd.contains(where: { $0.id == second.id }) else { return nil }
        nextScuffle = now.addingTimeInterval(max(35,150-chance*345))
        let victims = [first, second].filter { mold in
            !mold.kind.isSecret && state.molds.filter { $0.kind == mold.kind }.count > 1
        }
        if roll < chance*min(0.23,0.05+chance*0.42), herd.count > 3, let victim = victims.randomElement(),
           let index = state.molds.firstIndex(where: { $0.id == victim.id }) {
            state.molds.remove(at: index)
            save()
            return .exploded(victim.id)
        }
        return .fight
    }

    func reportScuffleLoss(_ kind: MoldKind) {
        announce(String(localized: "A scuffle! \(kind.entry.name) exploded."))
    }

    func claimChapter() {
        guard let chapter, canClaim else { return }
        state.spores += chapter.reward
        state.diamonds += 2
        state.chapter += 1
        announce(String(localized: "Journal reward collected"))
        save()
    }

    func markChapterAnnounced(_ index: Int) {
        guard unannouncedChapter == index else { return }
        state.announcedChapter = index
        save()
    }

    var riftJourney: RiftJourney { state.riftJourney! }

    var kingIsFree: Bool { riftJourney.passage == .kingFreed || riftJourney.passage == .complete }
    var isInHollow: Bool { riftJourney.passage == .hollow || riftJourney.passage == .kingFreed }

    var atRiftSummit: Bool {
        state.habitat == .rift && insideSecret == nil && isUnlocked(.rift)
            && Habitat.rift.trail.access(to: TrailMap.riftSummit, gates: expedition.gates)
    }

    func canFreeGuardian(_ index: Int) -> Bool {
        atRiftSummit && riftJourney.passage == .seeking
            && (0..<RiftJourney.guardianCount).contains(index) && !riftJourney.released.contains(index)
            && coreDiscovered == MoldKind.coreCount && state.crystals >= RiftJourney.crystalPrice
    }

    @discardableResult
    func freeGuardian(_ index: Int) -> Bool {
        guard sessionOpen, canFreeGuardian(index) else { return false }
        var journey = riftJourney
        journey.released.insert(index)
        journey.passage = journey.released.count == RiftJourney.guardianCount ? .finaleReady : .returnRequired
        journey.pendingVision = true
        state.crystals -= RiftJourney.crystalPrice
        state.discovered.insert(.metaphase)
        state.riftJourney = journey
        save()
        return true
    }

    func acknowledgeRiftVision() {
        guard riftJourney.pendingVision else { return }
        state.riftJourney?.pendingVision = false
        save()
    }

    @discardableResult
    func enterRift() -> Bool {
        guard sessionOpen, atRiftSummit, !riftJourney.pendingVision else { return false }
        switch riftJourney.passage {
        case .returnRequired:
            var journey = riftJourney
            journey.passage = .seeking
            restartExpedition(with: journey)
        case .finaleReady, .complete:
            let passage: RiftJourney.Passage = kingIsFree ? .kingFreed : .hollow
            state.riftJourney?.passage = passage
            worms.removeAll()
            save()
        default: return false
        }
        return true
    }

    func reachHollowCheckpoint(_ checkpoint: Int) {
        guard riftJourney.passage == .hollow, checkpoint == riftJourney.checkpoint + 1,
              checkpoint <= RiftJourney.finalCheckpoint else { return }
        state.riftJourney?.checkpoint = checkpoint
        save()
    }

    @discardableResult
    func freeMoldKing() -> Bool {
        guard sessionOpen, riftJourney.passage == .hollow,
              riftJourney.released.count == RiftJourney.guardianCount,
              riftJourney.checkpoint == RiftJourney.finalCheckpoint else { return false }
        state.discovered.insert(.god)
        state.riftJourney?.passage = .kingFreed
        save()
        return true
    }

    func leaveHollow() {
        guard isInHollow else { return }
        let passage: RiftJourney.Passage = kingIsFree ? .complete : .finaleReady
        state.riftJourney?.passage = passage
        nextWave = now.addingTimeInterval(25)
        save()
    }

    @discardableResult
    func startChallenge() -> Bool {
        guard sessionOpen, kingIsFree else { return false }
        var journey = RiftJourney()
        journey.challenge = true
        restartExpedition(with: journey)
        return true
    }

    private func restartExpedition(with journey: RiftJourney) {
        var next = RanchSave()
        var journey = journey
        journey.runID = UUID()
        next.riftJourney = journey
        if !journey.released.isEmpty { next.discovered.insert(.metaphase) }
        next.crystals = state.crystals
        next.diamonds = state.diamonds
        next.offlineHarvest = state.offlineHarvest
        next.purchaseToken = state.purchaseToken
        next.sporePurchases = state.sporePurchases
        next.keeper = state.keeper
        next.rabbit = RabbitProgress(finished: true, tips: rabbit.tips.subtracting([.rift]))
        next.expedition = ExpeditionSave(planetCoordinates: true, routes: [.cave])
        next.lastDailyFaeriePod = state.lastDailyFaeriePod
        next.pendingFaeriePod = state.pendingFaeriePod
        next.lastUpdate = now
        state = next
        setRiftCrown(false)
        worms.removeAll()
        recentBonds.removeAll()
        hatchParents.removeAll()
        insideSecret = nil
        faerie = false
        visibleRabbitTip = nil
        message = nil
        nextWave = now.addingTimeInterval(25)
        nextFaerie = now.addingTimeInterval(90)
        nextScuffle = now.addingTimeInterval(90)
        lastStrayCheck = now
        nextWildHatch = now
        nextRest = now
        residentSafeUntil = now
        protectedUntil = now
        save()
    }

    func moldDodgeChance(_ kind: MoldKind) -> Double {
        let chance = kind.disposition.dodge
        return riftJourney.challenge ? 0.30 + 0.70 * chance : chance
    }

    private func hatchFinished(summarize: Bool = false) {
        let ready = state.eggs.filter { $0.hatchAt <= now }
        guard !ready.isEmpty else { return }
        state.eggs.removeAll { $0.hatchAt <= now }
        var familiar: [Habitat:Int] = [:]
        for egg in ready {
            let home = egg.island ?? .cave
            if summarize && state.discovered.contains(egg.kind) { familiar[home,default:0] += 1 }
            editFarm(on:home) { $0.broods += 1 }
            let baby = addMold(egg.kind,hatchedAt:egg.hatchAt,island:home,source:.hatched)
            if home == state.habitat, now.timeIntervalSince(egg.hatchAt) < 3 {
                hatchParents[baby.id] = egg.parents ?? []
            }
        }
        for home in Habitat.flightChart {
            if let count = familiar[home] { queueNotice(.hatched(count,home)) }
        }
        save()
    }

    private func queueNotice(_ event: RanchNotice.Event) {
        state.notices = (state.notices ?? []) + [RanchNotice(event:event)]
    }

    func acknowledgeNotice(_ id: UUID) {
        guard state.notices?.first?.id == id else { return }
        state.notices?.removeFirst()
        save()
    }

    @discardableResult
    private func addMold(_ kind: MoldKind, hatchedAt: Date? = nil, island: Habitat? = nil,
                         source: MoldDiscovery.Source? = nil) -> RanchMold {
        let resident = RanchMold(kind:kind,hatchedAt:hatchedAt ?? now,island:island ?? state.habitat)
        state.molds.append(resident)
        if kind == .invisible { state.crystals += 12 }
        if !recordDiscovery(kind, source: source) {
            announce(hatchedAt == .distantPast ? String(localized: "\(kind.entry.name) settled in") : String(localized: "A little \(kind.entry.name) hatched"))
        }
        return resident
    }

    @discardableResult
    private func recordDiscovery(_ kind: MoldKind, source: MoldDiscovery.Source? = nil) -> Bool {
        guard state.discovered.insert(kind).inserted else { return false }
        if let source {
            state.pendingDiscoveries = (state.pendingDiscoveries ?? []) + [MoldDiscovery(kind: kind, source: source)]
        }
        state.diamonds += 1
        if kind.isCore { state.crystals += 1 }
        announce(String(localized: "Discovered \(kind.entry.name)!"))
        if kind.isCore && coreDiscovered == MoldKind.coreCount && !state.discovered.contains(.star) {
            state.pendingDiscoveries = (state.pendingDiscoveries ?? []) + [MoldDiscovery(kind: .star, source: .starfall)]
        }
        return true
    }

    func takeHatches() -> [UUID:[UUID]] {
        defer { hatchParents.removeAll() }
        return hatchParents
    }

    private func spend(_ price: Double) -> Bool {
        guard state.spores >= price else { return false }
        state.spores -= price
        return true
    }

    private func announce(_ text: String, at date: Date? = nil) {
        message = text
        messageUntil = (date ?? now).addingTimeInterval(4.5)
    }
}

extension RanchGame {
    var coreDiscovered: Int { state.discovered.filter(\.isCore).count }
    static let maxKeeperHealth = 3
    var health: Int { max(1,min(Self.maxKeeperHealth,state.keeperHealth ?? Self.maxKeeperHealth)) }
    var netCount: Int { (expedition.net?.count ?? 0) + (farm.inNet ? 1 : 0) }
    var farm: Homestead { farm(on:state.habitat) }
    func farm(on home: Habitat) -> Homestead { state.homesteads?[home] ?? Homestead() }

    private func editFarm(on home: Habitat? = nil, _ update: (inout Homestead) -> Void) {
        let home = home ?? state.habitat
        var farms = state.homesteads ?? [:]
        update(&farms[home,default:Homestead()])
        state.homesteads = farms
    }

    func buildingPrice(_ building: RanchBuilding) -> Int? {
        let level = farm.level(building)
        guard level < RanchBuilding.maxLevel else { return nil }
        if building == .plot, level == 0, state.habitat == .cave { return 0 }
        return Int(furthestPlanet.sporePrice(Double(building.cost(at: level))))
    }

    func build(_ building: RanchBuilding) {
        let level = farm.level(building)
        guard let price = buildingPrice(building), pastureLevel >= RanchBuilding.requiredPasture(for: level + 1),
              spend(Double(price)) else { return }
        editFarm { $0.buildings[building] = level+1 }
        packDisplacedSentries()
        announce(String(localized: "\(building.name) · Level \(level+1)"))
        save()
    }

    func tendGarden() {
        guard farm.level(.plot) > 0 else { return }
        if let ready = farm.harvestAt {
            guard ready <= now else { return }
            let yield = farm.cropYield
            editFarm { $0.feed += yield; $0.harvestAt = nil; $0.harvests += 1 }
            announce(String(localized: "Gathered \(yield) bundles of clover"))
        } else {
            editFarm { $0.harvestAt = now.addingTimeInterval(Homestead.cloverGrowingTime) }
            announce(String(localized: "Clover planted"))
        }
        save()
    }

    var mealSize: Int { max(1,(residents.count+5)/6) }
    func feedHerd() {
        let cost = mealSize, level = farm.level(.trough)
        guard level > 0, !residents.isEmpty, farm.fedUntil <= now, farm.feed >= cost else { return }
        editFarm { $0.feed -= cost; $0.fedUntil = now.addingTimeInterval(Double(Homestead.mealMinutes(at: level))*60); $0.meals += 1 }
        var affection = state.affection ?? [:]
        recentBonds.removeAll()
        for kind in Set(residents.map(\.kind)) {
            affection[kind,default:0] += 1
            if let value = affection[kind], value.isMultiple(of:12) { recentBonds[kind] = value / 12 }
        }
        state.affection = affection
        announce(String(localized: "The herd has eaten"))
        save()
    }

    func takeBondCelebrations() -> [MoldKind:Int] {
        defer { if !recentBonds.isEmpty { recentBonds.removeAll() } }
        return recentBonds
    }

    func incubationTime(for kind: MoldKind) -> TimeInterval {
        if learningRanch && !rabbit.paired && state.habitat == .cave { return 24 }
        return broodTime(for: kind)
    }

    private func broodTime(for kind: MoldKind) -> TimeInterval {
        let minutes: [Double] = [2, 5, 10, 20, 40, 60, 90, 120, 180, 240]
        let tier = min(kind.entry.breedingDepth - 1, minutes.count - 1)
        return (minutes[max(0, tier)] * 60 / (1 + 0.22 * Double(upgrade(.incubator)))).rounded(.up)
    }

    private func parentTransfers(for kind: MoldKind) -> [Int]? {
        let local = localNurseryKinds
        var transfers: [Int] = []
        for species in kind.entry.parents where !local.contains(species) {
            guard let i = state.molds.firstIndex(where: {
                $0.kind == species && $0.home != state.habitat && farm(on:$0.home).stray != $0.id
            }) else { return nil }
            transfers.append(i)
        }
        return transfers.isEmpty ? nil : transfers
    }

    func canTransferParents(for kind: MoldKind) -> Bool { parentTransfers(for:kind) != nil }
    func transferParents(for kind: MoldKind) {
        guard let indices = parentTransfers(for:kind) else { return }
        for i in indices { state.molds[i].island = state.habitat }
        announce(String(localized: "Breeding parents arrived at the lodge"))
        save()
    }

    var strayNest: WildNest? {
        guard let id = farm.stray, !farm.inNet, let mold = state.molds.first(where:{ $0.id == id }) else { return nil }
        return WildNest(id:"stray."+id.uuidString,site:site,kind:mold.kind,behavior:.hopper,area:0,
                        position:TrailMap.ranchCenter+[2.3,-TrailMap.pastureSize(pastureLevel).y-1.55],requiresSurvey:false)
    }

    private func overcrowding(_ herd: Int) -> Int {
        guard let capacity = pastureCapacity else { return 0 }
        return max(0, herd - capacity)
    }

    var strayCheckInterval: TimeInterval {
        let extra = overcrowding(residents.count)
        return extra == 0 ? 180 : max(18,70/(1+0.26*Double(extra-1)))
    }

    @discardableResult
    func checkFence(roll: Double = .random(in:0..<1)) -> RanchMold? {
        let herd = residents
        guard !learningRanch, herd.count >= 3, farm.stray == nil else { return nil }
        let extra = overcrowding(herd.count)
        let chance = extra == 0 ? 0.04 : min(0.92,0.42+0.09*Double(extra-1))
        guard roll < chance else { return nil }
        let adults = herd.filter { $0.kind.isCore && !$0.juvenile(at:now) }
        let restless = adults.filter { $0.kind.disposition == .restless || $0.kind.disposition == .skittish }
        guard let stray = (restless.isEmpty ? adults : restless).randomElement() else { return nil }
        editFarm { $0.stray = stray.id }
        announce(String(localized: "\(stray.kind.entry.name) slipped outside the pasture"))
        save()
        return stray
    }

    func routeStatus(_ destination: Habitat) -> String {
        guard let goal = FlightGoal.route(to:destination) else { return "" }
        let home = farm(on:goal.origin)
        return String(localized: "\(min(home.delivered,goal.deliveries))/\(goal.deliveries) delivered · \(min(home.broods,goal.broods))/\(goal.broods) broods · \(goal.fare.formatted()) spores")
    }
    func routeReady(_ destination: Habitat) -> Bool {
        if isUnlocked(destination) { return true }
        guard nextPlanet == destination, let goal = FlightGoal.route(to:destination), isUnlocked(goal.origin) else { return false }
        let home = farm(on:goal.origin)
        return home.delivered >= goal.deliveries && home.broods >= goal.broods && state.spores >= Double(goal.fare)
    }

    enum Bite { case missed, hurt, fainted }
    func biteKeeper(_ id: UUID) -> Bite {
        guard now >= protectedUntil, let index = worms.firstIndex(where:{ $0.id == id && $0.site == site && $0.nextBite <= now }) else { return .missed }
        let remaining = health - 1
        if remaining > 0 {
            state.keeperHealth = remaining
            worms[index].nextBite = now.addingTimeInterval(riftJourney.challenge ? 1.9 : 2.8)
            protectedUntil = now.addingTimeInterval(riftJourney.challenge ? 1.4 : 2.0)
            nextRest = now.addingTimeInterval(10)
            save()
            return .hurt
        }
        state.keeperHealth = Self.maxKeeperHealth
        worms.removeAll { $0.site == site }
        nextWave = now.addingTimeInterval(34)
        protectedUntil = now.addingTimeInterval(12)
        announce(String(localized: "You fainted"))
        save()
        return .fainted
    }

    @discardableResult
    func restAtHome() -> Bool {
        guard health < Self.maxKeeperHealth, now >= nextRest else { return false }
        state.keeperHealth = health+1
        nextRest = now.addingTimeInterval(10)
        save()
        return true
    }
}

extension RanchGame {
    var rabbit: RabbitProgress { state.rabbit ?? RabbitProgress(finished:true) }
    var learningRanch: Bool { state.keeper != nil && !rabbit.finished && state.habitat == .cave }
    var canReadTrailNotes: Bool { !learningRanch }
    var missingStarterParent: MoldKind? {
        let local = localNurseryKinds
        return MoldKind.bacteria.entry.parents.first { !local.contains($0) }
    }
    var rabbitStep: RabbitStep? {
        guard learningRanch else { return nil }
        let home = farm
        if rabbit.paired { return home.broods > 0 ? .farewell : .hatching }
        if netCount > 0 { return .home }
        if !rabbit.settled && home.delivered == 0 {
            return rabbit.walked ? .find : .walk
        }
        if home.level(.plot) == 0 { return .garden }
        if home.harvestAt == nil && home.harvests == 0 { return .plant }
        if home.level(.trough) == 0 { return .trough }
        if home.fedUntil <= now { return .feed }
        if home.level(.lodge) == 0 { return .lodge }
        if missingStarterParent != nil { return .findParent }
        return .nursery
    }
    func walkedWithRabbit() {
        guard rabbitStep == .walk else { return }
        state.rabbit?.walked = true
        save()
    }
    func finishRabbitWalkthrough() {
        state.rabbit?.finished = true
        nextWave = now.addingTimeInterval(9)
        save()
    }
    func canShowRabbitTip(_ tip: RabbitTip) -> Bool {
        visibleRabbitTip == tip || !rabbit.tips.contains(tip)
    }

    func showRabbitTip(_ tip: RabbitTip) {
        guard !rabbit.tips.contains(tip) else { return }
        visibleRabbitTip = tip
        state.rabbit?.tips.insert(tip)
        save()
    }

    func dismissRabbitTip(_ tip: RabbitTip) {
        if visibleRabbitTip == tip { visibleRabbitTip = nil }
    }

    var rabbitTip: RabbitTip? {
        guard rabbit.finished else { return nil }
        return RabbitTip.allCases.first { canShowRabbitTip($0) && isRabbitTipRelevant($0) }
    }

    private func isRabbitTipRelevant(_ tip: RabbitTip) -> Bool {
        switch tip {
        case .ship: return readyDestination != nil
        case .worm: return !activeWorms.isEmpty
        case .faerie: return faerie
        case .sentry: return upgrade(.sentry) > 0
        case .stray: return strayNest != nil
        case .dream: return state.habitat == .dream
        case .rift: return state.habitat == .rift
        case .journal: return canClaim
        case .harvest: return farm.harvestAt.map { $0 <= now } == true
        case .workshop: return state.spores >= upgradePrice(.sentry) && upgrade(.sentry) == 0
        case .deathRay: return upgrade(.deathRay) > 0 && !activeWorms.isEmpty
        case .transfer: return state.habitat != .cave && farm.level(.lodge) > 0
        case .trailGate, .hideaway: return false
        }
    }

    var finds: SecretFinds { state.secrets ?? SecretFinds() }
    func enterSecret(_ home: Habitat) -> Bool {
        guard home == state.habitat, home.trail.access(to:home.secret.area,gates:expedition.gates) else { return false }
        insideSecret = home
        if !finds.visited.contains(home) {
            var f = finds; f.visited.insert(home); state.secrets = f
            save()
        }
        return true
    }
    func leaveSecret() { insideSecret = nil }
    func openSecretCache(_ home: Habitat) -> Bool {
        guard insideSecret == home, home == state.habitat, !finds.opened.contains(home) else { return false }
        var f = finds; f.opened.insert(home); state.secrets = f
        state.spores += Double(home.secret.spores)
        save()
        return true
    }
    func catchSecretMold(_ home: Habitat) -> Bool {
        guard insideSecret == home, home == state.habitat, (finds.nextCatch[home] ?? .distantPast) <= now else { return false }
        var f = finds; f.nextCatch[home] = now.addingTimeInterval(900); state.secrets = f
        netCatch(home.secret.kind)
        save()
        return true
    }
}
