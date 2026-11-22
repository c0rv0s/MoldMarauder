import SceneKit

struct PlanetProp {
    let geometry: SCNGeometry
    let footing: PlanetFooting

    func placed(at point: TrailPoint, on area: TrailArea, scale: Float, yaw: Float, inset: Float = 0) -> SCNNode {
        let node = SCNNode(geometry:geometry)
        node.simdScale = .init(repeating:scale)
        PlanetSurface.place(node,at:point,height:area.elevation(at:point)-inset,yaw:yaw)
        footing.fit(to:node,on:area)
        return node
    }
}

extension PlanetGarden {
    mutating func recordFooting(from start: UInt32, segments: Int) {
        footing.add(Int(start)...(Int(start)+segments), from:mesh, down:frame.act([0,-1,0]))
    }

    mutating func seatRock(on area: TrailArea, at point: TrailPoint, radius: Float) -> Bool {
        let height = area.elevation(at:point)
        let metric = PlanetSurface.metric(at:point,height:height)
        let reach = radius*scale
        let footprint = (reach+0.10)/metric
        for i in 0..<8 {
            let angle = Float(i)*(.pi/4)
            guard area.contains(point+TrailPoint(cos(angle),sin(angle))*footprint) else { return false }
        }

        let x = TrailPoint(reach/metric.x,0), z = TrailPoint(0,reach/metric.y)
        let slopeX = (area.elevation(at:point+x)-area.elevation(at:point-x))/(2*reach)
        let slopeZ = (area.elevation(at:point+z)-area.elevation(at:point-z))/(2*reach)
        let up = PlanetSurface.normal(point)
        let normal = PlanetSurface.frame(point).act(simd_normalize([-slopeX,1,-slopeZ]))
        frame = simd_quatf(from:up,to:normal)*frame
        anchor = PlanetSurface.point(point,height-0.06)
        return true
    }
}

/// The open rims where a scenery model meets the ground, in model coordinates.
struct PlanetFooting {
    private var walls = ScenicMesh(painted:true)

    mutating func add(_ rim: ClosedRange<Int>, from mesh: ScenicMesh, down: SIMD3<Float>) {
        let start = UInt32(walls.vertices.count)
        for i in rim {
            let normal = SIMD3<Float>(mesh.normals[i])
            let horizontal = normal-down*simd_dot(normal,down)
            let side = simd_length_squared(horizontal) > 1e-8 ? simd_normalize(horizontal) : normal
            for _ in 0..<2 {
                walls.vertices.append(mesh.vertices[i])
                walls.normals.append(SCNVector3(side))
                walls.uv.append(mesh.uv[i])
                walls.colors.append(mesh.colors[i])
            }
            guard i < rim.upperBound else { continue }
            let k = start + UInt32(2*(i-rim.lowerBound))
            let edge = SIMD3<Float>(mesh.vertices[i+1])-SIMD3<Float>(mesh.vertices[i])
            let outward = normal+SIMD3<Float>(mesh.normals[i+1])
            if simd_dot(simd_cross(edge,down),outward) >= 0 {
                walls.quad(k,k+2,k+1,k+3)
            } else {
                walls.quad(k,k+1,k+2,k+3)
            }
        }
    }

    func fit(to model: SCNNode, on area: TrailArea, seatOnSlope: Bool = true) {
        guard !walls.vertices.isEmpty else { return }
        var fitted = walls
        let feet = stride(from:1,to:walls.vertices.count,by:2)
        if seatOnSlope {
            let center = model.simdPosition, up = simd_normalize(center)
            let origin = PlanetSurface.chart(center,near:area.center.y)
            let ground = PlanetSurface.point(origin,area.elevation(at:origin))
            var rise: Float = 0
            for i in feet {
                let rim = model.simdConvertPosition(SIMD3<Float>(walls.vertices[i]),to:nil)
                let point = PlanetSurface.chart(rim,near:area.center.y)
                let coast = area.coastFraction(at:point)
                let height = coast <= 1 ? area.elevation(at:point) : area.coastHeight(at:point,fraction:min(coast,1.085))
                rise = max(rise,simd_dot(PlanetSurface.point(point,height)-ground,up))
            }
            model.simdPosition += up*rise
        }
        // Every sidewall ends inside the ocean sphere, including at a cliff or between terrain samples.
        for i in feet {
            let rim = model.simdConvertPosition(SIMD3<Float>(walls.vertices[i]),to:nil)
            let bottom = simd_normalize(rim)*(PlanetSurface.radius-0.65)
            fitted.vertices[i] = SCNVector3(model.simdConvertPosition(bottom,from:nil))
        }
        let geometry = fitted.geometry()
        geometry.firstMaterial = model.geometry?.firstMaterial
        model.addChildNode(SCNNode(geometry:geometry))
    }
}
