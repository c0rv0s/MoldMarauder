import simd

/// Local detours between the banks and pasture gates chosen by the trail map.
enum TrailNavigation {
    static func isClear(from start: TrailPoint, to end: TrailPoint, open: (TrailPoint) -> Bool) -> Bool {
        let count = max(1,Int(ceil(simd_distance(start,end)/0.27)))
        return (1...count).allSatisfy { open(start+(end-start)*(Float($0)/Float(count))) }
    }

    static func wormBurrow(near prey: [TrailPoint], awayFrom keeper: TrailPoint,
                           canReach: (TrailPoint, TrailPoint) -> Bool,
                           onScreen: (TrailPoint) -> Bool) -> (point: TrailPoint, prey: TrailPoint)? {
        let keeperPosition = PlanetSurface.point(keeper,0)
        func distanceToKeeper(_ point: TrailPoint) -> Float {
            simd_distance_squared(PlanetSurface.point(point,0),keeperPosition)
        }
        var fallback: (point: TrailPoint, prey: TrailPoint)?
        for target in prey.sorted(by:{ distanceToKeeper($0) < distanceToKeeper($1) }) {
            let away = target-keeper
            let heading = atan2(away.y,away.x)
            for radius: Float in [1.7,2.5,3.4] {
                for index in 0..<16 {
                    let angle = heading + Float(index)*2.39996
                    let point = target + TrailPoint(cos(angle),sin(angle))*radius
                    guard distanceToKeeper(point) >= 6.5*6.5, canReach(point,target) else { continue }
                    if onScreen(point) { return (point,target) }
                    if fallback == nil { fallback = (point,target) }
                }
            }
        }
        return fallback
    }

    static func leg(from start: TrailPoint, to target: TrailPoint, open: (TrailPoint) -> Bool) -> [TrailPoint] {
        func clear(_ a: TrailPoint,_ b: TrailPoint) -> Bool {
            isClear(from:a,to:b,open:open)
        }
        var goal = target
        if !open(goal) {
            let delta = start-target
            let angle = atan2(delta.y,delta.x)
            search: for ring in 1...10 {
                for i in 0..<16 {
                    let turn = angle + Float((i+1)/2)*(i.isMultiple(of:2) ? -1 : 1)*Float.pi/8
                    let p = target + TrailPoint(cos(turn),sin(turn))*Float(ring)*0.26
                    if open(p) { goal = p; break search }
                }
            }
        }
        guard open(goal) else { return [] }
        if clear(start,goal) { return [goal] }

        typealias Cell = SIMD2<Int32>
        let step: Float = 0.53
        func point(_ cell: Cell) -> TrailPoint { start + TrailPoint(Float(cell.x),Float(cell.y))*step }
        let moves: [Cell] = [[1,0],[0,1],[-1,0],[0,-1],[1,1],[-1,1],[-1,-1],[1,-1]]
        var pending = [(cell:Cell.zero, score:simd_distance(start,goal))], visited = Set<Cell>()
        var cost: [Cell:Float] = [.zero:0], parent: [Cell:Cell] = [:]
        var last: Cell?
        while !pending.isEmpty && visited.count < 2400 {
            let current = pending.removeLast().cell
            guard visited.insert(current).inserted else { continue }
            let here = point(current)
            if simd_distance(here,goal)<2.8 && clear(here,goal) { last = current; break }
            for move in moves {
                let next = current &+ move, there = point(next)
                let g = cost[current,default:0] + simd_distance(here,there)
                guard !visited.contains(next), g < cost[next,default:.infinity], clear(here,there) else { continue }
                parent[next] = current
                cost[next] = g
                let f = g + simd_distance(there,goal)*1.08
                var low = 0, high = pending.count
                while low < high {
                    let mid = (low+high)/2
                    if pending[mid].score > f { low = mid+1 } else { high = mid }
                }
                pending.insert((next,f),at:low)
            }
        }
        guard var cell = last else { return [] }
        var reverse = [goal]
        while let previous = parent[cell] {
            reverse.append(point(cell))
            cell = previous
        }
        var path: [TrailPoint] = [], anchor = start, i = reverse.count-1
        while i >= 0 {
            var j = i
            while j > 0 && clear(anchor,reverse[j-1]) { j -= 1 }
            anchor = reverse[j]
            path.append(anchor)
            i = j-1
        }
        return path
    }
}
