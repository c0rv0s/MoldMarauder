import Foundation

enum MoldKind: Int, CaseIterable, Codable, Identifiable {
    case slime = 1, cave, sad, angry, alien, freckled, bacteria, flower, rock, hypno
    case pimply, aluminum, virus, bee, sick, rainbow, circuit, olive, coconut, dead, water, hologram, zombie, cloud, sand
    case coffee, storm, x, glass, orange, crystal, disaffected, nuclear, astronaut, slinky, magma, samurai, strawberry, kite, cryptid, angel, invisible, star, metaphase, god

    case dewdrop, foxglove, lanterncap, mossling, cicada, ammonite, saltlace, redOchre, polyp, sunstone, parasol, velvetGill, puffball, lacewing, morel, scimitar, mirage, datePalm, glasswing, dustDevil, scoria, sulfur, fireOpal, emberMoth, forge, duckweed, fenlight, mudskipper, kingfisher, bogPearl, lullaby, moonbow, echo, fulgurite, eventide

    case bellwether, nautilus, inkveil, hourglass, kilnheart, reedpiper, pillowmoon, prismoth

    case brineSkater, saltcube, scarletFan, tassel, pompom, loopback, brinebell, spindle

    var isSecret: Bool {
        (Self.bellwether.rawValue...Self.prismoth.rawValue).contains(rawValue) || self == .brinebell || self == .spindle
    }
    var id: Int { rawValue }
    var entry: MoldSpecies { MoldSpecies.catalog[rawValue - 1] }
    static let starters: [Self] = [.slime, .cave, .sad, .angry]
    var isCore: Bool { !isSecret && self != .star && self != .metaphase && self != .god }
    static let coreCount = allCases.filter(\.isCore).count
}

enum MoldStyle {
    case sprout, shards, droop, horns, antenna, freckles, spots, petals, spiral, metal
    case points, wings, rainbow, circuit, olive, shell, bones, drop, hologram, stitch
    case cloud, cup, storm, mask, glass, nuclear, helmet, spring, magma, crown, seeds, kite, star, halo
}

struct MoldSpecies {
    let kind: MoldKind
    let shortName: String
    var name: String { kind == .god ? shortName : String(localized: "\(shortName) Mold") }
    let color: UInt32
    let style: MoldStyle
    let parents: [MoldKind]
    var production: Double { 0.055 + Double(min(35,kind.rawValue)) * 0.003 }
    var breedingDepth: Int { Self.progression[kind.rawValue - 1].depth }
    var tapSpores: Int { Self.progression[kind.rawValue - 1].spores }

    init(_ kind: MoldKind, _ shortName: String, _ color: UInt32, _ style: MoldStyle, _ parents: [MoldKind] = []) {
        self.kind = kind
        self.shortName = shortName
        self.color = color
        self.style = style
        self.parents = parents
    }

    private typealias Progression = (depth: Int, spores: Int, planet: Int)
    private static let progression: [Progression] = {
        var fixedRewards: [MoldKind: Int] = [
            .slime: 1, .cave: 1, .sad: 2, .angry: 2,
            .metaphase: 24, .star: 28, .god: 32
        ]
        for planet in Habitat.flightChart {
            fixedRewards[planet.secret.kind] = 5 + 2 * planet.routeIndex
        }
        var values: [MoldKind: Progression] = [:]
        func value(_ kind: MoldKind) -> Progression {
            if let cached = values[kind] { return cached }
            let parents = kind.entry.parents.map(value)
            let depth = (parents.map(\.depth).max() ?? -1) + 1
            let recipe = (parents.map(\.spores).max() ?? 0) + 1 + max(0, parents.count - 2)
            let spores: Int
            if let fixed = fixedRewards[kind] {
                spores = fixed
            } else if let home = kind.wildHome {
                let behindGate = home.habitat.trail.areas[home.nest.area].cost > 0
                let wild = 2 + 2 * home.habitat.routeIndex + (behindGate ? 1 : 0)
                spores = home.nest.requiresSurvey ? wild : min(wild, recipe)
            } else {
                spores = recipe
            }
            let planet = kind.wildHome?.habitat.routeIndex ?? parents.map(\.planet).max() ?? 0
            let result = (depth, spores, planet)
            values[kind] = result
            return result
        }
        return catalog.map { value($0.kind) }
    }()

    static let nurseryRecipes = catalog.filter { !$0.parents.isEmpty }.sorted {
        let a = progression[$0.kind.rawValue-1], b = progression[$1.kind.rawValue-1]
        return (a.planet,a.depth,$0.kind.rawValue) < (b.planet,b.depth,$1.kind.rawValue)
    }

    static let fieldGuideOrder = catalog.filter { $0.kind.isCore }
        + catalog.filter { !$0.kind.isCore && !$0.kind.isSecret }
        + catalog.filter { $0.kind.isSecret }

    static let catalog: [Self] = [
        .init(.slime, String(localized: "Slime"), 0x8DE845, .sprout),
        .init(.cave, String(localized: "Cave"), 0x8C85D9, .shards),
        .init(.sad, String(localized: "Sad"), 0x70B9FF, .droop),
        .init(.angry, String(localized: "Angry"), 0xFF805F, .horns),
        .init(.alien, String(localized: "Alien"), 0x67DCC4, .antenna, [.slime, .angry]),
        .init(.freckled, String(localized: "Freckled"), 0xFAB778, .freckles, [.slime, .cave, .sad]),
        .init(.bacteria, String(localized: "Bacteria"), 0xC5E965, .spots, [.slime, .cave]),
        .init(.flower, String(localized: "Flower"), 0xF886AA, .petals, [.slime, .bacteria, .rock]),
        .init(.rock, String(localized: "Rock"), 0xA395B5, .shards, [.cave, .angry]),
        .init(.hypno, String(localized: "Hypno"), 0xB58AFF, .spiral, [.alien, .angry, .freckled]),
        .init(.pimply, String(localized: "Pimply"), 0xF6A2A3, .freckles, [.freckled, .angry, .cave]),
        .init(.aluminum, String(localized: "Aluminum"), 0xB8CFD4, .metal, [.rock, .angry]),
        .init(.virus, String(localized: "Virus"), 0xBE86D3, .points, [.bacteria]),
        .init(.bee, String(localized: "Bee"), 0xFFC94B, .wings, [.flower, .freckled]),
        .init(.sick, String(localized: "Sick"), 0xC1C56E, .spots, [.bacteria, .slime]),
        .init(.rainbow, String(localized: "Rainbow"), 0xF68DCB, .rainbow, [.slime, .alien, .hypno, .sad]),
        .init(.circuit, String(localized: "Circuit"), 0x55D6AA, .circuit, [.aluminum, .freckled]),
        .init(.olive, String(localized: "Olive"), 0xB9C961, .olive, [.flower, .bacteria, .bee]),
        .init(.coconut, String(localized: "Coconut"), 0xB58469, .shell, [.flower, .cave, .bee]),
        .init(.dead, String(localized: "Dead"), 0xA2B6BA, .bones, [.sick, .bacteria]),
        .init(.water, String(localized: "Water"), 0x60CFFF, .drop, [.hypno, .rock, .pimply]),
        .init(.hologram, String(localized: "Hologram"), 0x70ECD9, .hologram, [.circuit, .alien]),
        .init(.zombie, String(localized: "Zombie"), 0x9CCE89, .stitch, [.dead, .virus]),
        .init(.cloud, String(localized: "Cloud"), 0xF4EBFC, .cloud, [.rainbow, .flower]),
        .init(.sand, String(localized: "Sand"), 0xF2CD88, .spots, [.rock, .aluminum, .angry, .pimply, .water]),
        .init(.coffee, String(localized: "Coffee"), 0xBD8E6E, .cup, [.coconut, .water, .bacteria]),
        .init(.storm, String(localized: "Storm"), 0x8381BC, .storm, [.hypno, .cloud]),
        .init(.x, String(localized: "X"), 0x000000, .mask, [.rainbow, .hologram]),
        .init(.glass, String(localized: "Glass"), 0xABEEE9, .glass, [.sand, .water, .slime]),
        .init(.orange, String(localized: "Orange"), 0xFFA647, .sprout, [.coconut, .sand, .bacteria]),
        .init(.crystal, String(localized: "Crystal"), 0x978AF2, .shards, [.hypno, .rock, .water, .storm]),
        .init(.disaffected, String(localized: "Disaffected"), 0xA8C7DD, .droop, [.rainbow, .circuit, .crystal]),
        .init(.nuclear, String(localized: "Nuclear"), 0x7FEE32, .nuclear, [.zombie, .storm, .crystal]),
        .init(.astronaut, String(localized: "Astronaut"), 0x88BFE2, .helmet, [.alien, .nuclear]),
        .init(.slinky, String(localized: "Slinky"), 0xC389ED, .spring, [.rainbow, .coconut, .circuit, .nuclear]),
        .init(.magma, String(localized: "Magma"), 0xFF7C58, .magma, [.rock, .nuclear]),
        .init(.samurai, String(localized: "Samurai"), 0xE37681, .crown, [.aluminum, .magma]),
        .init(.strawberry, String(localized: "Strawberry"), 0xCF0C1E, .seeds, [.orange, .water, .bacteria, .slinky]),
        .init(.kite, String(localized: "Kite"), 0x69BDC5, .kite, [.orange, .strawberry, .coffee, .circuit]),
        .init(.cryptid, String(localized: "Cryptid"), 0x7763AC, .horns, [.hologram, .astronaut, .kite, .nuclear, .samurai]),
        .init(.angel, String(localized: "Angel"), 0xF7D77E, .wings, [.hologram, .slinky, .kite, .nuclear, .flower]),
        .init(.invisible, String(localized: "Invisible"), 0xC8FFEC, .glass, [.cryptid, .angel]),
        .init(.star, String(localized: "Star"), 0xFFF07F, .star),
        .init(.metaphase, String(localized: "Metaphase"), 0xA784FF, .halo),
        .init(.god, String(localized: "Mold King"), 0xFFEBC3, .crown),
        .init(.dewdrop, String(localized: "Dewdrop"), 0x68CAD5, .drop, [.slime, .sad]),
        .init(.foxglove, String(localized: "Foxglove"), 0xBF86D1, .petals, [.flower, .sad]),
        .init(.lanterncap, String(localized: "Lanterncap"), 0xF2C35C, .cup, [.cave, .bacteria]),
        .init(.mossling, String(localized: "Mossling"), 0x97BC64, .sprout, [.slime, .freckled]),
        .init(.cicada, String(localized: "Cicada"), 0xB6CA76, .wings, [.bee, .mossling]),
        .init(.ammonite, String(localized: "Ammonite"), 0xDCAD80, .spiral, [.rock, .sand]),
        .init(.saltlace, String(localized: "Saltlace"), 0xEEE2CA, .shards, [.ammonite, .rock]),
        .init(.redOchre, String(localized: "Red Ochre"), 0xD57554, .spots, [.rock, .angry]),
        .init(.polyp, String(localized: "Polyp"), 0xF09D92, .antenna, [.ammonite, .flower]),
        .init(.sunstone, String(localized: "Sunstone"), 0xFFB45B, .glass, [.saltlace, .redOchre]),
        .init(.parasol, String(localized: "Parasol"), 0x86AEBD, .cup, [.lanterncap, .flower]),
        .init(.velvetGill, String(localized: "Velvet Gill"), 0xAA79BB, .droop, [.parasol, .cave]),
        .init(.puffball, String(localized: "Puffball"), 0xD2CDB5, .cloud, [.parasol, .bacteria]),
        .init(.lacewing, String(localized: "Lacewing"), 0x7BD8B2, .wings, [.puffball, .bee]),
        .init(.morel, String(localized: "Morel"), 0xB09769, .shell, [.velvetGill, .rock]),
        .init(.scimitar, String(localized: "Crescent"), 0xE0B45A, .horns, [.sand, .rock]),
        .init(.mirage, String(localized: "Mirage"), 0x9FDBE2, .hologram, [.scimitar, .water]),
        .init(.datePalm, String(localized: "Date Palm"), 0x88AC68, .sprout, [.coconut, .sunstone]),
        .init(.glasswing, String(localized: "Glasswing"), 0xB3D9DB, .wings, [.mirage, .glass]),
        .init(.dustDevil, String(localized: "Dust Devil"), 0xDEAD87, .spiral, [.scimitar, .storm]),
        .init(.scoria, String(localized: "Scoria"), 0x805F68, .spots, [.magma, .rock]),
        .init(.sulfur, String(localized: "Sulfur"), 0xF0D763, .points, [.scoria, .bacteria]),
        .init(.fireOpal, String(localized: "Fire Opal"), 0xFF965C, .glass, [.scoria, .crystal]),
        .init(.emberMoth, String(localized: "Ember Moth"), 0xEC927D, .wings, [.sulfur, .lacewing]),
        .init(.forge, String(localized: "Forge"), 0xA397B0, .metal, [.fireOpal, .aluminum]),
        .init(.duckweed, String(localized: "Duckweed"), 0x9BC75E, .petals, [.water, .olive]),
        .init(.fenlight, String(localized: "Fenlight"), 0xBCF6B4, .halo, [.duckweed, .lanterncap]),
        .init(.mudskipper, String(localized: "Mudskipper"), 0x93AE9B, .freckles, [.duckweed, .sand]),
        .init(.kingfisher, String(localized: "Kingfisher"), 0x68C3D3, .wings, [.fenlight, .water]),
        .init(.bogPearl, String(localized: "Bog Pearl"), 0xDCC3DB, .shell, [.mudskipper, .saltlace]),
        .init(.lullaby, String(localized: "Lullaby"), 0xB2A1DF, .cloud, [.cloud, .velvetGill]),
        .init(.moonbow, String(localized: "Moonbow"), 0xDCB9F6, .rainbow, [.lullaby, .rainbow]),
        .init(.echo, String(localized: "Echo"), 0x9BBAEA, .halo, [.moonbow, .hologram]),
        .init(.fulgurite, String(localized: "Fulgurite"), 0xC59BEF, .shards, [.storm, .glass]),
        .init(.eventide, String(localized: "Eventide"), 0x9A7EB7, .star, [.fulgurite, .echo]),
        .init(.bellwether, String(localized: "Bellwether"), 0xA8D3A4, .petals),
        .init(.nautilus, String(localized: "Nautilus"), 0xE8A17C, .shell),
        .init(.inkveil, String(localized: "Inkveil"), 0x7E87C9, .cup),
        .init(.hourglass, String(localized: "Hourglass"), 0xE5BF71, .glass),
        .init(.kilnheart, String(localized: "Kilnheart"), 0xCC6851, .magma),
        .init(.reedpiper, String(localized: "Reedpiper"), 0xA4B866, .sprout),
        .init(.pillowmoon, String(localized: "Pillowmoon"), 0xD8B2D6, .cloud),
        .init(.prismoth, String(localized: "Prismoth"), 0xA296E4, .wings),
        .init(.brineSkater, String(localized: "Brine Skater"), 0x94D6DE, .drop, [.water, .rock]),
        .init(.saltcube, String(localized: "Saltcube"), 0xD9E7EC, .shards, [.rock, .brineSkater]),
        .init(.scarletFan, String(localized: "Scarlet Fan"), 0xEE646C, .petals, [.brineSkater, .saltcube]),
        .init(.tassel, String(localized: "Tassel"), 0xF1AA78, .sprout, [.cloud, .flower]),
        .init(.pompom, String(localized: "Pompom"), 0xF28FC3, .cloud, [.tassel, .cloud]),
        .init(.loopback, String(localized: "Loopback"), 0x9DCFD9, .spring, [.tassel, .pompom]),
        .init(.brinebell, String(localized: "Brinebell"), 0xB65470, .glass),
        .init(.spindle, String(localized: "Spindle"), 0xB9A1E3, .spiral),
    ]
}

enum Habitat: String, CaseIterable, Codable, Identifiable {
    case cave, forest, yurt, apartment, yacht, space, dream, rift, saltern, tuft

    var id: Self { self }

    var endemicSpecies: [MoldKind] {
        switch self {
        case .cave: [.dewdrop,.mossling]
        case .forest: [.ammonite,.redOchre]
        case .yurt: [.parasol,.velvetGill]
        case .apartment: [.scimitar,.datePalm]
        case .yacht: [.scoria,.sulfur]
        case .space: [.duckweed,.mudskipper]
        case .dream: [.lullaby,.moonbow]
        case .rift: [.echo,.fulgurite]
        case .saltern: [.brineSkater,.saltcube,.scarletFan]
        case .tuft: [.tassel,.pompom,.loopback]
        }
    }

    static let flightChart: [Self] = [.cave,.forest,.saltern,.yurt,.tuft,.apartment,.yacht,.space,.dream,.rift]

    var routeIndex: Int { Self.flightChart.firstIndex(of: self) ?? 0 }

    func sporePrice(_ base: Double) -> Double {
        let percent = 100 + 10 * routeIndex * (routeIndex + 1)
        return (base * Double(percent) / 100).rounded()
    }

    var name: String {
        switch self {
        case .cave: String(localized: "Gloamwell Wood")
        case .forest: String(localized: "Sundried Reef")
        case .yurt: String(localized: "Sporeveil Jungle")
        case .apartment: String(localized: "Saffron Dune Sea")
        case .yacht: String(localized: "Cinderwake")
        case .space: String(localized: "Willowmire")
        case .dream: String(localized: "Dream")
        case .rift: String(localized: "Rift")
        case .saltern: String(localized: "Vermilion Saltern")
        case .tuft: String(localized: "Tumbletuft Downs")
        }
    }

    var level: Int {
        switch self {
        case .cave: 1
        case .forest: 2
        case .yurt: 4
        case .apartment: 6
        case .yacht: 9
        case .space: 12
        case .saltern: 3
        case .tuft: 5
        case .dream, .rift: 0
        }
    }

    var detail: String {
        switch self {
        case .cave: String(localized: "An enchanted woodland of lantern flowers and sunlit streams.")
        case .forest: String(localized: "Branching coral fossils rise out of rust-red sandstone.")
        case .yurt: String(localized: "Vines wind over mushroom caps and across deep spore gullies.")
        case .apartment: String(localized: "One ribbon of water feeds the palms between the dunes.")
        case .yacht: String(localized: "Basalt causeways cross molten channels beneath open calderas.")
        case .space: String(localized: "Cypress knees, hanging moss and lily pads crowd the dark channels.")
        case .dream: String(localized: "Cloud islands outside the Time Prisons.")
        case .saltern: String(localized: "Scarlet fan trees wade in red brine between sheets of white salt.")
        case .tuft: String(localized: "Pastel fleece rolls into hills, dotted with tassels and crooked velvet spires.")
        case .rift: String(localized: "The torn seam of the Space Time Matrix.")
        }
    }
}
