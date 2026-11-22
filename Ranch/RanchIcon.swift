import SwiftUI

enum RanchIcon: String {
    case spores, health, ranch, net, sentry, deathRay, pack, journal, guide, workshop, settings
    case close, garden, trough, lodge, clover, pasture, lock, search, level, diamond
    case trailMarker, broods, worm, faerie, keeper, saves, next, sealRift, zapper, incubator, spritz, sporeMill
    case add, selected, duplicate, rename, delete, options, turn, mystery
    case gloamwell, sundriedReef, sporeveil, saffronDunes, cinderwake, willowmire, sleepingCourt, brokenFold, saltern, tuft

    var assetName: String { "RanchIcon-\(rawValue)" }

    var image: Image { Image(decorative: assetName).renderingMode(.original) }

    func view(size: CGFloat = 19) -> some View {
        image.resizable().scaledToFit().frame(width: size, height: size)
    }

    func label(_ title: String, size: CGFloat = 19) -> some View {
        Label {
            Text(title)
        } icon: {
            view(size: size)
        }
    }
}

extension Habitat {
    var icon: RanchIcon {
        switch self {
        case .cave: .gloamwell
        case .forest: .sundriedReef
        case .yurt: .sporeveil
        case .apartment: .saffronDunes
        case .yacht: .cinderwake
        case .space: .willowmire
        case .dream: .sleepingCourt
        case .saltern: .saltern
        case .tuft: .tuft
        case .rift: .brokenFold
        }
    }
}

extension RanchBuilding {
    var icon: RanchIcon {
        switch self {
        case .plot: .garden
        case .trough: .trough
        case .lodge: .lodge
        }
    }
}

extension RanchUpgrade {
    var icon: RanchIcon {
        switch self {
        case .laser: .zapper
        case .sentry: .sentry
        case .incubator: .incubator
        case .spritz: .spritz
        case .deathRay: .deathRay
        case .sporeMill: .sporeMill
        }
    }
}
