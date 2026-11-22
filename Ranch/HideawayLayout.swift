import simd

/// Cross sections of the walkable shelf, from the back wall to the cutaway front.
struct HideawaySection {
    let z, left, right, height: Float

    init(_ z: Float, _ left: Float, _ right: Float, _ height: Float = 0) {
        self.z = z; self.left = left; self.right = right; self.height = height
    }

    func at(_ across: Float) -> SIMD3<Float> {
        [left + (right-left)*across, height, z]
    }
}

enum HideawayPlace: String, CaseIterable { case door, cache, mold }

struct HideawayLayout {
    let sections: [HideawaySection]
    let door, cache, mold: TrailPoint
    let doorYaw: Float

    func section(at depth: Float) -> HideawaySection {
        let z = max(sections[0].z,min(sections.last!.z,depth))
        let i = sections.indices.dropFirst().first { sections[$0].z >= z }!
        let a = sections[i-1], b = sections[i], t = (z-a.z)/(b.z-a.z)
        return .init(z,a.left+(b.left-a.left)*t,a.right+(b.right-a.right)*t,a.height+(b.height-a.height)*t)
    }

    func position(_ point: TrailPoint) -> SIMD3<Float> {
        [point.x, section(at:point.y).height, point.y]
    }

    func position(of place: HideawayPlace) -> SIMD3<Float> {
        switch place {
        case .door: position(door)
        case .cache: position(cache)
        case .mold: position(mold)
        }
    }

    func landing(for place: HideawayPlace) -> SIMD3<Float> {
        let target = position(of:place)
        let step: TrailPoint = place == .door ? [sin(doorYaw),cos(doorYaw)] : [0,1]
        return insideShelf([target.x,target.z] + step * (place == .door ? 1.12 : 0.72))
    }

    func insideShelf(_ point: TrailPoint) -> SIMD3<Float> {
        let row = section(at:max(sections[0].z+0.20,min(sections.last!.z-0.20,point.y)))
        return [max(row.left+0.20,min(row.right-0.20,point.x)),row.height,row.z]
    }

    func route(from start: SIMD3<Float>, to end: SIMD3<Float>) -> [SIMD3<Float>] {
        let low = min(start.z,end.z), high = max(start.z,end.z)
        var seams = sections.filter { low < $0.z && $0.z < high }
        if start.z > end.z { seams.reverse() }
        // Crossing each seam inside its ends keeps every leg on a convex floor panel.
        return seams.map { row in
            let t = (row.z-start.z)/(end.z-start.z)
            let x = start.x + (end.x-start.x)*t
            return [max(row.left+0.25,min(row.right-0.25,x)),row.height,row.z]
        } + [end]
    }
}

extension Habitat {
    var hideawayLayout: HideawayLayout {
        switch self {
        case .cave: // The tunnel opens into a bell chamber beneath the roots.
            .init(sections:[.init(-3.6,-2.6,2.5,0.42),.init(-1.7,-3.7,3.6,0.42),.init(0.3,-3.9,2.7,0.18),
                            .init(1.7,-3.2,1.2),.init(3.4,-2.7,-0.2)],
                  door:[-2.05,2.25],cache:[2.5,-1.95],mold:[-1.8,-1.45],doorYaw:2.48)
        case .forest: // A hooked bank skirts the water on the inside of the bend.
            .init(sections:[.init(-3.5,-2.7,2.75,0.48),.init(-2.1,-4.1,2.3,0.40),.init(-0.7,-4.3,-0.65,0.2),
                            .init(0.9,-3.7,-0.85,0.06),.init(2.1,-3.3,1.35),.init(3.45,-1.9,3.45)],
                  door:[2.08,3.0],cache:[-2.95,-0.85],mold:[1.20,-2.68],doorYaw:-2.22)
        case .yurt: // A gallery between shelves leads down to the reading floor.
            .init(sections:[.init(-3.0,-3.5,3.45,0.52),.init(-1.65,-3.5,3.45,0.52),.init(-0.55,-2.65,2.1,0.20),
                            .init(1.8,-3.7,2.1,0.20),.init(3.0,-3.7,0.65,0.20)],
                  door:[2.58,-2.23],cache:[-2.65,-2.20],mold:[-1.35,1.55],doorYaw:-0.95)
        case .apartment: // The broad instrument court pinches down to an access stair.
            .init(sections:[.init(-3.1,-2.45,2.15,0.12),.init(-1.65,-4.05,3.6,0.12),.init(0.95,-4.05,3.6,0.12),
                            .init(2.35,-2.5,2.3,0.12),.init(3.45,0.15,2.15,0.46)],
                  door:[1.45,2.71],cache:[-2.70,0.95],mold:[1.85,-0.75],doorYaw:-2.42)
        case .yacht: // The loading bay narrows into a raised fireman's gallery.
            .init(sections:[.init(-3.2,-3.7,0.9,0.64),.init(-1.5,-3.7,1.1,0.64),.init(-0.5,-1.65,1.3,0.32),
                            .init(0.5,-1.55,3.75,0.06),.init(2.75,-1.55,3.75,0.06)],
                  door:[-2.83,-2.20],cache:[2.85,1.4],mold:[-0.43,-1.8],doorYaw:0.8)
        case .space: // A turning plank walk joins the stilt hut and landing.
            .init(sections:[.init(-3.3,-3.75,0.8,0.78),.init(-1.15,-3.75,0.8,0.78),.init(-0.9,-1.8,0.2,0.78),
                            .init(0.95,0.65,2.35,0.52),.init(1.45,-0.30,3.8,0.52),.init(3.15,-0.30,3.8,0.52)],
                  door:[3.02,2.3],cache:[-2.73,-2.1],mold:[0.65,2.12],doorYaw:-2.26)
        case .dream: // An attic landing with a narrow eave and a projecting hatch.
            .init(sections:[.init(-2.85,-3.68,3.4,0.48),.init(0.25,-3.68,3.4,0.48),.init(1.35,-2.85,3.4,0.48),
                            .init(1.6,-2.85,-0.45,0.40),.init(3.05,-2.85,-0.45,0.12)],
                  door:[-1.92,2.05],cache:[2.65,0.68],mold:[-1.55,-1.10],doorYaw:2.92)
        case .saltern: // The choir loft flares out above a narrow processional aisle.
            .init(sections:[.init(-3.25,-3.85,3.85,0.60),.init(-1.15,-3.85,3.85,0.60),.init(-0.35,-1.55,1.55,0.32),
                            .init(1.9,-1.55,1.55,0.08),.init(2.9,-2.55,2.55,0.08)],
                  door:[0.05,2.22],cache:[2.90,-1.82],mold:[-2.20,-2.02],doorYaw:2.25)
        case .tuft: // A folded ribbon unrolls from the loom toward the spindle.
            .init(sections:[.init(-3.15,-1.8,3.7,0.47),.init(-1.65,-2.5,3.7,0.47),.init(-0.35,-3.9,2.05,0.28),
                            .init(1.35,-3.65,0.65,0.12),.init(2.95,-1.15,2.25,0.31)],
                  door:[2.9,-2.25],cache:[0.96,2.36],mold:[-2.6,0.22],doorYaw:-1.0)
        case .rift: // Two broken plates meet at a slanted glass bridge.
            .init(sections:[.init(-3.4,0.0,3.38,0.70),.init(-2.35,-0.85,4.0,0.70),.init(-1.12,-0.90,2.6,0.70),
                            .init(-0.98,0.12,1.48,0.70),.init(0.82,-1.95,-0.65,0.22),.init(0.99,-3.35,0.85,0.22),
                            .init(2.45,-4.0,1.40,0.22),.init(3.35,-2.45,0.90,0.22)],
                  door:[-2.92,1.9],cache:[-0.15,2.45],mold:[2.58,-2.26],doorYaw:0.80)
        }
    }
}
