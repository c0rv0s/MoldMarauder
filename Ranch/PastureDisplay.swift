import Foundation

enum PastureDisplay {
    static let limit = 60

    static func residents(from herd: [RanchMold], level: Int, arrivals: Set<UUID>,
                          interacting: Set<UUID>, departing: Int) -> [RanchMold] {
        let capacity = max(0, limit - departing)
        let grazingSpots = min(capacity, 24 + level * 4)
        if herd.count <= grazingSpots { return herd }

        var shown: [RanchMold] = []
        var ids: Set<UUID> = []
        var kinds: Set<MoldKind> = []
        var grazingIDs: Set<UUID> = []
        func add(_ mold: RanchMold) {
            if ids.insert(mold.id).inserted {
                shown.append(mold)
            }
            if kinds.insert(mold.kind).inserted { grazingIDs.insert(mold.id) }
        }

        // Finish visible interactions, then give each species a spot before showing duplicates.
        let newest = herd.reversed()
        if !interacting.isEmpty {
            for mold in newest where interacting.contains(mold.id) {
                if shown.count == capacity { return shown }
                add(mold)
            }
        }
        let recent = arrivals.isEmpty ? [] : newest.filter { arrivals.contains($0.id) }
        for mold in recent where !kinds.contains(mold.kind) {
            if shown.count == capacity { return shown }
            add(mold)
        }
        for mold in newest where !kinds.contains(mold.kind) {
            if shown.count == capacity { return shown }
            add(mold)
        }
        // Keep the established herd on screen as new molds leave the backpack.
        for mold in herd {
            if grazingIDs.count >= grazingSpots || shown.count == capacity { break }
            add(mold)
            grazingIDs.insert(mold.id)
        }
        for mold in recent {
            if shown.count == capacity { break }
            add(mold)
        }
        return shown
    }
}
