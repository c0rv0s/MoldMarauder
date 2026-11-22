import Foundation

protocol KeeperSwatch: CaseIterable, RawRepresentable, Hashable where RawValue == String {
    var name: String { get }
    var color: UInt32 { get }
}

enum KeeperSkin: String, Codable, KeeperSwatch {
    case porcelain, sand, honey, copper, umber, mahogany, espresso

    var name: String {
        switch self {
        case .porcelain: String(localized: "Porcelain")
        case .sand: String(localized: "Sand")
        case .honey: String(localized: "Honey")
        case .copper: String(localized: "Copper")
        case .umber: String(localized: "Umber")
        case .mahogany: String(localized: "Mahogany")
        case .espresso: String(localized: "Espresso")
        }
    }

    var color: UInt32 {
        switch self {
        case .porcelain: 0xF3CCB6
        case .sand: 0xE4AE8A
        case .honey: 0xD59A65
        case .copper: 0xC98460
        case .umber: 0xA1694E
        case .mahogany: 0x784735
        case .espresso: 0x50322B
        }
    }
}

enum KeeperHair: String, Codable, KeeperSwatch {
    case ink, chestnut, auburn, wheat, silver, plum, sage

    var name: String {
        switch self {
        case .ink: String(localized: "Ink")
        case .chestnut: String(localized: "Chestnut")
        case .auburn: String(localized: "Auburn")
        case .wheat: String(localized: "Wheat")
        case .silver: String(localized: "Silver")
        case .plum: String(localized: "Plum")
        case .sage: String(localized: "Sage")
        }
    }

    var color: UInt32 {
        switch self {
        case .ink: 0x332D39
        case .chestnut: 0x745043
        case .auburn: 0xB05D42
        case .wheat: 0xD8AA67
        case .silver: 0xCDC4BC
        case .plum: 0x934A82
        case .sage: 0x799384
        }
    }
}

enum KeeperCut: String, Codable, CaseIterable {
    case swept, curls, bun

    var name: String {
        switch self {
        case .swept: String(localized: "Swept")
        case .curls: String(localized: "Curls")
        case .bun: String(localized: "Bun")
        }
    }
}

enum KeeperJacket: String, Codable, KeeperSwatch {
    case spruce, berry, ochre, indigo, moss

    var name: String {
        switch self {
        case .spruce: String(localized: "Spruce")
        case .berry: String(localized: "Berry")
        case .ochre: String(localized: "Ochre")
        case .indigo: String(localized: "Indigo")
        case .moss: String(localized: "Moss")
        }
    }

    var color: UInt32 {
        switch self {
        case .spruce: 0x458C85
        case .berry: 0xAC5C76
        case .ochre: 0xCC9856
        case .indigo: 0x687AA6
        case .moss: 0x889360
        }
    }
}

struct KeeperAppearance: Codable, Equatable {
    var skin: KeeperSkin = .copper
    var hair: KeeperHair = .plum
    var cut: KeeperCut = .swept
    var jacket: KeeperJacket = .spruce
    var outfit: KeeperOutfit?
}

extension KeeperAppearance {
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        skin = try fields.decode(KeeperSkin.self, forKey: .skin)
        hair = try fields.decode(KeeperHair.self, forKey: .hair)
        cut = try fields.decode(KeeperCut.self, forKey: .cut)
        jacket = try fields.decode(KeeperJacket.self, forKey: .jacket)
        let outfitID = try fields.decodeIfPresent(String.self, forKey: .outfit)
        outfit = outfitID.flatMap(KeeperOutfit.init(rawValue:))
    }
}

enum KeeperOutfit: String, CaseIterable, Identifiable, Codable {
    // Raw values also identify previously purchased products.
    case santa = "acornScout"
    case raver = "sporecapForager"
    case bee = "honeybeeCourier"
    case mummy = "tidepoolDiver"
    case bokChoy = "bokChoy"
    case banana = "lanternMoth"
    case kitsune = "clockworkPilot"
    case shaman = "cometRider"
    case cat = "auroraMonarch"
    case bunny = "riftSovereign"

    var id: String { rawValue }
    var productID: String { "com.SpaceyDreams.MoldMarauder.Ranch.outfit." + rawValue }
    var isCharacter: Bool { self != .santa && self != .raver }

    var name: String {
        switch self {
        case .santa: String(localized: "Santa Keeper")
        case .raver: String(localized: "Neon Raver")
        case .bee: String(localized: "Bramble Bee")
        case .mummy: String(localized: "Moonlit Mummy")
        case .bokChoy: String(localized: "Baby Bok Choy")
        case .banana: String(localized: "Banana Buddy")
        case .kitsune: String(localized: "Lantern Kitsune")
        case .shaman: String(localized: "Shaman")
        case .cat: String(localized: "Alley Cat")
        case .bunny: String(localized: "Punk Bunny")
        }
    }

    var detail: String {
        switch self {
        case .santa: String(localized: "A fur-trimmed Santa suit and a sack of ranch gifts.")
        case .raver: String(localized: "Light up the trail in headphones and neon bracelets.")
        case .bee: String(localized: "Fly along the trail on two pairs of little wings.")
        case .mummy: String(localized: "Explore in linen wraps with a turquoise scarab.")
        case .bokChoy: String(localized: "A little sprout with a swaying crown of green leaves.")
        case .banana: String(localized: "A curved little banana with a mint bow tie.")
        case .kitsune: String(localized: "A three-tailed fox in a hand-painted festival mask.")
        case .shaman: String(localized: "A skull-masked forest spirit with a jade-lit staff.")
        case .cat: String(localized: "A grumpy street cat in a hot-pink eared hoodie.")
        case .bunny: String(localized: "A glossy pink punk rabbit in a studded choker.")
        }
    }

    var colors: (cloth: UInt32, trim: UInt32, accent: UInt32) {
        switch self {
        case .santa: (0xC63C4A, 0x4A3440, 0xFFF1D6)
        case .raver: (0x443154, 0x26243A, 0x58F4DF)
        case .bee: (0xF4B33B, 0x4C3543, 0xFBDF82)
        case .mummy: (0xEAD8AF, 0x554765, 0x8CE8CF)
        case .bokChoy: (0xCDE3A3, 0x4B9264, 0xA5E38D)
        case .banana: (0xF7CB50, 0x75513B, 0xFFECA0)
        case .kitsune: (0xDE7849, 0x5C3C53, 0xF8BB76)
        case .shaman: (0x34433C, 0x2B2427, 0x8FF0C4)
        case .cat: (0x25222C, 0x1D1A22, 0xFF3D8B)
        case .bunny: (0x26222B, 0x26222B, 0xF4B3C4)
        }
    }
}
