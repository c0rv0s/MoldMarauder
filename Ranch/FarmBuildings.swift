import SceneKit

extension RanchArt {
    func farmStructure(_ kind: RanchBuilding, level: Int, habitat: Habitat) -> SCNNode {
        let body = SCNNode(), house = SCNNode(), p = habitat.farmPalette
        guard level > 0 else {
            box(body,p.frame,0,0.27,0,0.12,0.54,0.12)
            box(body,p.wall,0,0.52,0,0.69,0.39,0.11)
            beam(body,p.frame,[-0.12,0.52,0.07],[0.12,0.52,0.07],0.028)
            beam(body,p.frame,[0,0.41,0.07],[0,0.63,0.07],0.028)
            return body.flattenedClone()
        }

        let size = kind.lot(at: level).size
        switch kind {
        case .plot: garden(body, house, habitat, level, size)
        case .trough: feedMill(body, house, habitat, level, size)
        case .lodge: lodge(body, house, habitat, level, size)
        }
        if level >= 2 {
            let height: Float = switch kind {
            case .plot: level < 4 ? 0.34*Float(level) : level == 4 ? 1.33 : 1.95
            case .trough: 0.33*Float(level)
            case .lodge: 0.80+0.17*Float(level)
            }
            farmSupports(body,habitat:habitat,size:size,height:height,level:level)
        }
        let walls = body.flattenedClone()
        walls.name = "walls"
        if kind == .plot { walls.addChildNode(cloverBed(level:level,size:size)) }
        if kind == .trough { walls.addChildNode(troughFeed(size:size)) }
        house.addChildNode(walls)

        let foundation = SCNNode()
        let raised: Float
        switch habitat {
        case .space:
            raised = 0.27
            for x in [-size.x,size.x] {
                for z in [-size.y,size.y] {
                    farmDrum(foundation,p.frame,at:[x*0.40,0.12,z*0.39],base:0.11,top:0.085,height:0.44)
                }
            }
        case .dream:
            raised = 0.21
            for i in 0..<8 {
                let angle = Float(i) * .pi/4
                oval(foundation,0xF1DDEB,cos(angle)*size.x*0.34,0.08,sin(angle)*size.y*0.32,
                     size.x*0.17,0.19,size.y*0.20)
            }
        default: raised = 0.08
        }
        box(foundation,p.frame,0,raised,0,CGFloat(size.x),0.14,CGFloat(size.y))
        let root = SCNNode()
        let footing = foundation.flattenedClone()
        footing.name = "foundation"
        root.addChildNode(footing)
        house.name = "house"
        house.position.y = raised + 0.06
        root.addChildNode(house)
        return root
    }

    private func garden(_ body: SCNNode, _ house: SCNNode, _ habitat: Habitat, _ level: Int,
                        _ size: TrailPoint) {
        let p = habitat.farmPalette, w = size.x, d = size.y
        for row in 0..<level {
            let bedWidth = (w-0.22)/Float(level)
            let x = (Float(row)+0.5-Float(level)/2)*bedWidth
            box(body,0x694532,x,0.11,0,CGFloat(bedWidth-0.065),0.20,CGFloat(d-0.17))
            for end: Float in [-1,1] {
                box(body,p.wall,x,0.18,end*(d*0.5-0.07),CGFloat(bedWidth),0.19,0.12)
            }
        }
        if level <= 3 {
            let high: Float = [0,0.39,1.14,1.84][level]
            let span = w * (level == 1 ? 0.53 : 0.95)
            let back = -d*0.27
            for side: Float in [-1,1] {
                beam(body,p.frame,[side*span*0.41,0.11,back],[side*span*0.41,high,back],0.054)
            }
            beam(body,p.trim,[-span*0.46,high,back],[span*0.46,high,back],0.057)
            if level > 1 {
                for i in 0..<(level+1) {
                    let x = (Float(i)/Float(level)-0.5)*span*0.82
                    beam(body,p.trim,[x,0.31,back],[x,high,back],0.024)
                }
            }
            house.addChildNode(farmRoof(habitat,width:span,depth:d*(level == 3 ? 0.66 : 0.41),
                                        rise:0.18+Float(level)*0.24,at:[0,high,back]))
            return
        }

        let tall = level == 5, eave: Float = tall ? 1.98 : 1.30
        let rise: Float = tall ? 1.57 : 0.96
        let rx = w*0.47, rz = d*0.46
        let glass = SCNMaterial()
        glass.diffuse.contents = pigment(blendPigments(0x87DBCF,p.roof,0.23))
        glass.specular.contents = pigment(0xE5FFEE)
        glass.transparency = 0.46
        glass.isDoubleSided = true
        glass.writesToDepthBuffer = false
        var panes = ScenicMesh()
        let bays = tall ? 12 : 8
        func rib(_ bay: Int, _ band: Int) -> SIMD3<Float> {
            let a = 2 * Float.pi * Float(bay)/Float(bays)
            let latitude = Float(max(0,band-1)) * .pi/6
            let y = band == 0 ? 0.22 : eave+sin(latitude)*rise
            return [rx*cos(a)*cos(latitude),y,rz*sin(a)*cos(latitude)]
        }
        for bay in 0..<bays {
            for band in 0...3 {
                let a = rib(bay,band), b = rib(bay+1,band)
                let c = rib(bay,band+1), d = rib(bay+1,band+1)
                let normal = simd_normalize(simd_cross(c-a,b-a))
                let start = UInt32(panes.vertices.count)
                for vertex in [a,c,b,d] { panes.vertex(vertex,normal:normal,u:0,v:0) }
                panes.quad(start,start+1,start+2,start+3)
                beam(body,p.trim,a,c,band == 0 ? 0.060 : 0.038)
                if band <= 2 { beam(body,p.frame,a,b,band == 1 ? 0.067 : 0.032) }
            }
        }
        let glazing = SCNNode(geometry:panes.geometry())
        glazing.geometry?.firstMaterial = glass
        glazing.renderingOrder = 3
        house.addChildNode(glazing)
        let crown = eave+rise-0.09
        farmDrum(body,p.wall,at:[0,crown+0.13,0],base:w*0.15,top:w*0.13,height:0.39,sides:8)
        house.addChildNode(farmRoof(habitat,width:w*0.40,depth:w*0.39,rise:tall ? 1.05 : 0.62,at:[0,crown+0.31,0]))
        if tall {
            for side: Float in [-1,1] {
                let x = side*rx*0.79
                farmDrum(body,p.wall,at:[x,0.78,0.13],base:0.51,top:0.46,height:1.55,sides:8)
                house.addChildNode(farmRoof(habitat,width:1.20,depth:1.12,rise:0.92,at:[x,1.55,0.13]))
            }
        }
    }

    private func feedMill(_ body: SCNNode, _ house: SCNNode, _ habitat: Habitat, _ level: Int,
                          _ size: TrailPoint) {
        let p = habitat.farmPalette, w = size.x, d = size.y, lip = d*0.30
        for side: Float in [-1,1] {
            box(body,p.frame,0,0.36,lip+side*0.22,CGFloat(w),0.40,0.12).eulerAngles.x = side*0.18
            box(body,p.trim,side*(w/2-0.065),0.36,lip,0.13,0.48,0.53)
        }
        box(body,0x523B37,0,0.17,lip,CGFloat(w-0.13),0.09,0.43)
        let z = -d*0.17
        if level < 3 {
            let high: Float = level == 1 ? 0.43 : 1.28
            let span = w*(level == 1 ? 0.46 : 1)
            let x = level == 1 ? -w*0.23 : 0
            for side: Float in [-1,1] {
                beam(body,p.wall,[x+side*span*0.35,0.05,z],[x+side*span*0.35,high,z],0.066)
            }
            house.addChildNode(farmRoof(habitat,width:span,depth:d*0.68,rise:level == 1 ? 0.26 : 0.65,at:[x,high,z]))
            if level == 2 { oval(body,0xD6B277,x+0.40,0.64,z,0.28,0.46,0.23) }
            return
        }
        let height: Float = level == 3 ? 1.85 : level == 4 ? 2.96 : 4.10
        let radius = min(d*0.45,w*0.29)
        farmDrum(body,p.wall,at:[0,height/2,z],base:radius,top:radius*0.74,height:height,sides:8)
        for fraction: Float in [0.26,0.76,0.98] {
            let r = radius*(1-0.26*fraction)+0.055
            farmDrum(body,p.trim,at:[0,height*fraction,z],base:r,top:r,height:0.11,sides:8)
        }
        house.addChildNode(farmRoof(habitat,width:radius*2.28,depth:radius*2.20,rise:height*0.37,at:[0,height,z]))
        let siloCount = level == 5 ? 2 : 1
        for side in 0..<siloCount {
            let x = w*(side == 0 ? -0.32 : 0.32)
            let h = height*(side == 0 ? 0.60 : 0.46), r = w*0.125
            farmDrum(body,p.wall,at:[x,h/2,z],base:r,top:r,height:h)
            for band: Float in [0.20,0.80] { hoop(body,p.frame,CGFloat(r),0.038,x,h*band,z) }
            house.addChildNode(farmRoof(habitat,width:r*2.40,depth:r*2.40,rise:r*1.45,at:[x,h,z]))
        }
        if level < 4 { return }
        let wheel = SCNNode(), reach = w*0.55
        for i in 0..<4 {
            let arm = SCNNode()
            box(arm,p.frame,0,reach*0.50,0,0.11,CGFloat(reach),0.115)
            box(arm,p.trim,reach*0.106,reach*0.68,0.019,CGFloat(reach*0.26),CGFloat(reach*0.62),0.064)
            for rib: Float in [0.43,0.67,0.91] {
                box(arm,p.wall,reach*0.105,reach*rib,0.073,CGFloat(reach*0.28),0.046,0.046)
            }
            let vane = arm.flattenedClone()
            vane.eulerAngles.z = Float(i) * .pi/2
            wheel.addChildNode(vane)
        }
        oval(wheel,p.lamp,0,0,0.09,0.19,0.19,0.16,glow:true)
        wheel.position = .init(0,height*0.74,z+radius+0.11)
        wheel.eulerAngles.z = 0.48
        house.addChildNode(wheel)
        if !UIAccessibility.isReduceMotionEnabled {
            wheel.runAction(.repeatForever(.rotateBy(x:0,y:0,z:2 * .pi,duration:18)))
        }
    }

    private func lodge(_ body: SCNNode, _ house: SCNNode, _ habitat: Habitat, _ level: Int, _ size: TrailPoint) {
        let p = habitat.farmPalette, w = size.x, d = size.y, tier = Float(level)
        let mainHeight = 0.85+0.17*tier
        box(body,p.wall,0,mainHeight/2,0,CGFloat(w*0.94),CGFloat(mainHeight),CGFloat(d*0.88),bevel:0.12)
        box(body,p.frame,0,0.16,0,CGFloat(w),0.29,CGFloat(d*0.94))
        for i in 0..<level {
            let x = ((Float(i)+0.5)/tier-0.5)*w*0.90
            oval(body,p.frame,x,0.52,d*0.44,0.32,0.41,0.085)
            oval(body,0xCCAD73,x,0.21,d*0.46,0.32,0.10,0.12)
            oval(body,p.lamp,x,0.90,d*0.45,0.078,0.076,0.042,glow:true)
        }
        house.addChildNode(farmRoof(habitat,width:w*1.07,depth:d*1.04,rise:0.56+0.10*tier,at:[0,mainHeight,0]))
        if level >= 2 {
            let x = w*0.31
            box(body,p.frame,x,mainHeight+0.46,-d*0.22,0.23,1.16,0.27)
            box(body,p.trim,x,mainHeight+1.05,-d*0.22,0.35,0.17,0.37)
        }
        if level < 3 { return }
        let upper = mainHeight+0.37, upperHeight = 0.70+(tier-3)*0.32
        box(body,p.wall,0,upper+upperHeight/2,-0.04,CGFloat(w*0.62),CGFloat(upperHeight),CGFloat(d*0.63))
        for i in 0..<(level-1) {
            let x = ((Float(i)+0.5)/Float(level-1)-0.5)*w*0.60
            let z = d*0.315
            box(body,p.frame,x,upper+upperHeight*0.55,z,0.33,0.48,0.09)
            box(body,p.lamp,x,upper+upperHeight*0.55,z+0.047,0.21,0.34,0.032)
        }
        house.addChildNode(farmRoof(habitat,width:w*0.73,depth:d*0.78,rise:tier*0.28,at:[0,upper+upperHeight,-0.04]))
        if level < 4 { return }
        let galleryZ = d*0.38
        box(body,p.trim,0,upper+0.04,galleryZ,CGFloat(w*0.67),0.14,CGFloat(d*0.23))
        for bay in 0...level {
            let x = (Float(bay)/tier-0.5)*w*0.64
            beam(body,p.frame,[x,upper+0.10,d*0.47],[x,upper+0.40,d*0.47],0.039)
        }
        beam(body,p.trim,[-w*0.34,upper+0.40,d*0.47],[w*0.34,upper+0.40,d*0.47],0.047)
        let towers = level == 5 ? 2 : 1
        for i in 0..<towers {
            let x = w*(i == 0 ? -0.35 : 0.35), z = d*(i == 0 ? -0.17 : 0.18)
            let radius = w*0.135
            let h = upper+upperHeight+(i == 0 ? 0.84 : 0.32)
            farmDrum(body,p.wall,at:[x,h/2,z],base:radius,top:radius*0.92,height:h,sides:8)
            farmDrum(body,p.trim,at:[x,h-0.18,z],base:radius,top:radius*1.08,height:0.23,sides:8)
            oval(body,p.frame,x,h-0.59,z+radius*0.90,radius*0.38,0.34,0.05)
            oval(body,p.lamp,x,h-0.58,z+radius*0.95,radius*0.22,0.24,0.043,glow:true)
            let rise = radius*(level == 5 ? 3.0 : 2.4)
            house.addChildNode(farmRoof(habitat,width:radius*2.59,depth:radius*2.59,rise:rise,at:[x,h,z]))
            if level == 5 && i == 0 {
                let mast = h+rise
                beam(body,p.trim,[x,h+rise*0.44,z],[x,mast+0.58,z],0.039)
                box(body,p.roof,x+0.24,mast+0.39,z,0.49,0.25,0.051)
            }
        }
    }
}
