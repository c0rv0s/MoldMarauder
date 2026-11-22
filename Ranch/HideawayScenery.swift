import SceneKit

extension RanchArt {
    func hideawayTerrain(_ home: Habitat, layout: HideawayLayout) -> SCNNode {
        let root = SCNNode(), scenery = SCNNode()
        root.addChildNode(hideawayShelf(home,layout))
        switch home {
        case .cave: bellrootBurrow(scenery)
        case .forest: fossilGrotto(scenery)
        case .yurt: inkcapLibrary(scenery)
        case .apartment: buriedOrrery(scenery)
        case .yacht: bankedKiln(scenery)
        case .space: reedkeeperHut(scenery,layout)
        case .dream: moonAttic(scenery)
        case .saltern: saltOrgan(scenery)
        case .tuft: bobbinLoom(scenery,layout)
        case .rift: glassSanctum(scenery,layout)
        }
        // Bake nested props into room coordinates before SceneKit batches their geometry.
        let parts = SCNNode()
        scenery.enumerateChildNodes { node,_ in
            guard let mesh = node.geometry else { return }
            let part = SCNNode(geometry:mesh)
            part.simdTransform = node.simdConvertTransform(matrix_identity_float4x4,to:scenery)
            parts.addChildNode(part)
        }
        root.addChildNode(parts.flattenedClone())
        return root
    }

    private func hideawayShelf(_ home: Habitat, _ layout: HideawayLayout) -> SCNNode {
        let s = home.secret, rows = layout.sections
        var mesh = ScenicMesh(painted:true)
        let timber = home == .space || home == .dream || home == .yurt
        let top: UInt32 = switch home {
        case .space: 0xA2794E
        case .dream: 0xAD8179
        case .yurt: 0x937D81
        case .yacht: 0x715A58
        default: s.ground
        }
        func face(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ tone: UInt32) {
            let n = simd_normalize(simd_cross(b-a,c-a)), k = UInt32(mesh.vertices.count)
            for p in [a,b,c,d] { mesh.vertex(p,normal:n,u:p.x,v:p.z,color:tone) }
            mesh.quad(k,k+1,k+2,k+3)
        }
        for (index,pair) in zip(rows,rows.dropFirst()).enumerated() {
            let (back,front) = pair
            let bands = max(1,Int(ceil((front.z-back.z)/(timber ? 0.28 : 0.49))))
            let tiles = timber ? 3 : 8
            for band in 0..<bands {
                let a = layout.section(at:back.z+(front.z-back.z)*Float(band)/Float(bands))
                let b = layout.section(at:back.z+(front.z-back.z)*Float(band+1)/Float(bands))
                for tile in 0..<tiles {
                    let u = Float(tile)/Float(tiles), v = Float(tile+1)/Float(tiles)
                    let grain = sin(Float(band*31+tile*71+index*19))
                    var tone = blendPigments(top,grain > 0 ? 0xFAD6A6 : 0x473849,abs(grain)*(timber ? 0.17 : 0.035))
                    if home == .tuft { tone = [0xD899AD,0xE7B097,0xA2AEAF,0x947F9E,0xE8C28C][(band+index*2)%5] }
                    if home == .rift && index == 3 { tone = blendPigments(0x75C6CB,s.light,Float((tile+band)%3)*0.22) }
                    face(a.at(u),b.at(u),a.at(v),b.at(v),tone)
                }
                if timber {
                    let lip = SIMD3<Float>(0,0.004,0), seam = SIMD3<Float>(0,0,0.025)
                    face(a.at(0)+lip,a.at(0)+lip+seam,a.at(1)+lip,a.at(1)+lip+seam,0x6F5454)
                }
            }
        }
        let contour = rows.map { $0.at(0) } + rows.reversed().map { $0.at(1) }
        let thickness: Float = switch home {
        case .space,.dream,.tuft: 0.22
        case .rift: 1.35
        case .saltern: 0.68
        default: 0.9
        }
        for i in contour.indices {
            let a = contour[i], b = contour[(i+1)%contour.count]
            func edge(_ point: SIMD3<Float>, _ level: Float) -> SIMD3<Float> {
                let taper: Float = timber || home == .tuft ? 1 : 1-level*0.085
                return [point.x*taper,point.y-level*thickness,point.z*taper]
            }
            for (upper,lower,tone): (Float,Float,UInt32) in [(0,0.13,top),(0.13,0.42,s.stone),(0.42,0.52,blendPigments(top,s.stone,0.48)),(0.52,1,blendPigments(s.stone,0x352C43,0.40))] {
                face(edge(a,upper),edge(a,lower),edge(b,upper),edge(b,lower),tone)
            }
        }
        let floor = SCNNode(geometry:mesh.geometry())
        floor.geometry?.firstMaterial = material(0xFFFFFF)
        if home == .cave || home == .forest || home == .apartment || home == .yacht {
            let finish = material(0xFFFFFF).copy() as! SCNMaterial
            finish.shaderModifiers = [.surface:"""
                #pragma body
                float2 p = _surface.diffuseTexcoord;
                float grit = fract(sin(dot(floor(p*43.0),float2(12.9898,78.233)))*43758.54);
                float vein = sin(p.y*13.5 + p.x*2.3 + 1.9*sin(p.x*2.4+p.y*1.7));
                _surface.diffuse.rgb *= 0.95 + 0.07*grit + 0.035*vein;
                """]
            floor.geometry?.firstMaterial = finish
        }
        floor.name = "floor"
        return floor
    }

    /// A flat-sided cut of rock or masonry, traced in elevation and extruded toward the viewer.
    @discardableResult
    private func panel(_ parent: SCNNode, _ points: [SIMD2<Float>], _ tone: UInt32,
                       _ depth: CGFloat, _ at: SIMD3<Float>, bevel: CGFloat = 0.035) -> SCNNode {
        let path = UIBezierPath()
        for (index,p) in points.enumerated() {
            let point = CGPoint(x:CGFloat(p.x),y:CGFloat(p.y))
            if index == 0 { path.move(to:point) } else { path.addLine(to:point) }
        }
        path.close()
        let shape = SCNShape(path:path,extrusionDepth:depth)
        shape.chamferRadius = bevel
        return node(shape,tone,at:SCNVector3(at),on:parent)
    }

    private func placeRelic(_ home: Habitat, in parent: SCNNode, at p: SIMD3<Float>, scale: Float) {
        let relic = secretRelic(home)
        relic.simdPosition = p; relic.simdScale = .init(repeating:scale)
        parent.addChildNode(relic)
    }

    private func bellrootBurrow(_ r: SCNNode) {
        // Exposed soil and an amber-lit pocket under an old tree.
        let wall: [SIMD2<Float>] = [[-4,-0.7],[-3.9,2.4],[-3.1,3.4],[-1.8,3.8],[0.3,3.55],[1.7,3.0],[3.3,3.15],[3.7,1.5],[3.5,-0.7]]
        panel(r,wall,0x514847,1.40,[0,0,-3.46])
        panel(r,[[-2.7,0],[-2.6,1.7],[-1.7,2.65],[-0.3,2.78],[1.1,2.28],[1.8,1.05],[1.75,0]],0x312E39,0.15,[0,0.33,-2.76])
        for (x,y,z,sx,sy,sz): (Float,Float,Float,Float,Float,Float) in [
            (-3.22,0.78,-2.58,0.96,1.41,0.86),(-2.62,2.39,-2.96,1.20,0.81,0.93),
            (-1.38,3.07,-3.17,1.08,0.57,0.97),(0.39,3.03,-3.20,1.31,0.49,0.91),
            (2.12,2.57,-3.13,1.07,0.65,0.85),(2.91,1.28,-2.80,0.68,1.24,0.85)] {
            rock(r,0x686152,x,y,z,sx,sy,sz,turn:x*0.15)
            if y > 2 {
                rock(r,0x78845B,x,y+sy*0.70,z-0.1,sx*0.91,sy*0.48,sz*0.88,turn:x*0.15)
            }
        }
        let roots: [[SIMD3<Float>]] = [
            [[-3.85,-0.1,1.0],[-3.88,1.5,-0.2],[-3.28,3.12,-1.95],[-1.62,3.75,-2.6],[0.35,3.64,-2.95],[2.75,2.95,-3.15]],
            [[3.48,0,-0.45],[3.46,1.42,-1.48],[2.66,2.80,-2.12],[1.20,3.30,-2.33],[-0.55,3.12,-2.38],[-1.72,2.95,-2.50]],
            [[-3.55,0,2.18],[-3.37,0.64,1.38],[-3.56,1.05,0.75],[-3.67,1.61,-0.35],[-3.61,2.05,-1.16],[-3.4,2.55,-1.7]]
        ]
        for (i,path) in roots.enumerated() {
            tendril(r,i == 1 ? 0x69513D : 0x775C41,points:path,radii:[0.54,0.44,0.38,0.30,0.19,0.07])
            tendril(r,0x8B7951,points:path.map { $0+[0,0.18,0.19] },radii:[0.10,0.09,0.08,0.055,0.035,0.015])
        }
        for i in 0..<9 {
            let x = -2.38+Float(i)*0.53, length=0.36+0.47*abs(sin(Float(i)*1.8))
            let start = SIMD3<Float>(x,3.28+0.36*cos(x),-2.22+0.14*cos(x*2))
            let tip = start+[0.12,-length,0.08]
            tendril(r,0x788353,points:[start,start+[0.05,-length*0.50,0.15],tip],radii:[0.039,0.030,0.024])
            farmDrum(r,0xE8AC52,at:tip-[0,0.13,0],base:0.17,top:0.055,height:0.28,lit:true)
            oval(r,0xFFE8A3,tip.x,tip.y-0.31,tip.z,0.06,0.09,0.06,glow:true)
        }
        placeRelic(.cave,in:r,at:[0.02,0.42,-2.18],scale:1.20)
        for (x,z,h): (Float,Float,Float) in [(-3.03,-1.67,0.55),(-2.78,-1.91,0.29),
                                              (2.43,-2.62,0.43),(2.78,-2.65,0.31),(-3.44,0.38,0.24)] {
            let y=Habitat.cave.hideawayLayout.section(at:z).height
            let stem=SIMD3<Float>(x,y,z)
            beam(r,0xC0A77D,stem,stem+[0,h,0],0.052)
            oval(r,0xD89B58,x,y+h,z,h*0.50,h*0.21,h*0.45)
        }
        var growth = PlanetGarden()
        for i in 0..<18 {
            let t = Float(i)/17, x = -3.44+7*t
            growth.anchor = [x,3.16+0.53*sin(t*4.1),-3.65]
            growth.sprig(0.65+0.3*abs(cos(x*4)),color:i%3 == 0 ? 0xA7AC70 : 0x758353)
        }
        let floor = Habitat.cave.hideawayLayout
        for (x,z,size): (Float,Float,Float) in [(-3.32,0.40,1.03),(-3.30,-1.75,0.96),
                                               (2.89,-0.80,0.92),(2.02,0.64,0.65),(0.35,2.14,0.62)] {
            growth.anchor=floor.position([x,z])
            for i in 0..<7 {
                let a=Float(i)*2.40, side=SIMD3<Float>(cos(a),0,sin(a)), across=SIMD3<Float>(-sin(a),0,cos(a))
                let tip=(side*0.48+[0,0.66,0])*size
                growth.branch(.zero,tip,0.016,0.006,0xD1BF79)
                for j in 1..<6 {
                    let t=Float(j)/6, width=(1-t*0.72)*0.24*size, p=tip*t
                    for sign:Float in [-1,1] {
                        growth.leaf(from:p,to:p+across*sign*width+tip*0.16,width:width*0.30,tone:j%2 == 0 ? 0x719367 : 0xA1AF72)
                    }
                }
            }
        }
        for j in 0..<8 {
            let x=Float(j)*0.72-2.65, y=3.22+0.3*cos(x)
            tendril(r,0x6D7850,points:[[x,y,-2.95],[x+0.07,y-0.35,-2.66],[x-0.03,y-0.73,-2.58]],
                    radii:[0.044,0.031,0.012])
        }
        node(growth.mesh.geometry(),0xFFFFFF,on:r)
    }

    private func fossilGrotto(_ r: SCNNode) {
        // The cliff overhang and shell bed wrap a surviving pool.
        let cliff: [SIMD2<Float>] = [[-4.4,-0.75],[-4.4,1.4],[-3.6,2.55],[-1.1,3.35],[0.6,3.18],[2.15,2.6],[3.5,2.4],[4,0.8],[3.4,-0.75]]
        panel(r,cliff,0xAD6B53,1.0,[0,0,-3.57])
        for i in 0..<4 {
            let h=Float(i)*0.45
            panel(r,[[-4.0,0],[-3.6,0.28],[-1.5,0.64],[0.75,0.34],[2.7,0.65],[3.1,0.55],[0.7,0.10],[-1.6,0.46]],i%2 == 0 ? 0xD99D75 : 0xBC7C5D,0.12,[0,h,-3.02])
        }
        for (x,y,z,sx,sy,sz): (Float,Float,Float,Float,Float,Float) in [
            (-3.74,1.16,-2.66,0.70,1.01,0.83),(-3.43,2.05,-3.00,1.01,0.50,0.92),
            (-1.67,2.72,-3.43,1.30,0.39,0.66),(2.99,1.13,-2.72,0.70,0.79,0.83),
            (3.48,0.49,-1.65,0.58,0.69,0.80)] {
            rock(r,0xB47D67,x,y,z,sx,sy,sz,turn:0.2*x)
        }
        var basin = PlanetGarden()
        basin.rings([0.6,-0.85,0.12],[4.0,0.82,2.82],[(0.61,0,0x926958),(0.90,0.40,0xB78167),
                    (1,0.72,0xD9A37C),(0.985,0.95,0xE9BC93),(0.90,1,0xC79A77),(0.84,0.73,0x579892)],sides:30)
        node(basin.mesh.geometry(),0xFFFFFF,on:r)
        let water = oval(r,0x388F93,0.64,-0.13,0.15,3.71,0.13,2.54,gloss:true)
        water.eulerAngles.y = -0.14
        for i in 0..<3 {
            let ripple=hoop(r,i == 1 ? 0x98DAC5 : 0x67B7B0,CGFloat(0.53+Float(i)*0.28),0.019,1.60,0.002,0.16)
            ripple.simdScale.z=0.58
        }
        // A ribbed scallop valve, half embedded in the back wall.
        let fan = SCNNode(); fan.simdPosition=[1.10,0.61,-2.89]; r.addChildNode(fan)
        var ribs: [SIMD2<Float>] = [[0,0]]
        for i in 0...18 {
            let a=Float(i)*2.54/18-1.27, radius:Float = i%2 == 0 ? 2.10 : 2.0
            let p = SIMD2<Float>(sin(a)*radius,cos(a)*radius)
            ribs.append(p)
            if i%2 == 0 { beam(fan,0xEFC9A0,[0,0,0.17],[p.x,p.y,0.17],0.043) }
        }
        panel(fan,ribs,0xD8987E,0.27,.zero)
        for (x,z,scale): (Float,Float,Float) in [(3.35,0.77,0.85),(3.45,-0.70,0.60),(-3.75,-1.72,0.49)] {
            for j in 0..<3 {
                let base=SIMD3<Float>(x,0,z), fork=base+[Float(j-1)*0.16,scale*0.60,0], tip=fork+[Float(j-1)*0.27,scale*0.55,0.08]
                tendril(r,0xCE886E,points:[base,fork,tip],radii:[0.14,0.10,0.047])
                beam(r,0xE7A386,fork,fork+[0.21,0.29,-0.1],0.055)
            }
        }
    }

    private func inkcapLibrary(_ r: SCNNode) {
        for bay in 0..<3 {
            let x=Float(bay-1)*2.30
            box(r,0x4E404F,x,1.70,-3.20,2.34,3.4,0.38)
            for level in 0..<3 {
                let y=0.54+Float(level)*0.91
                box(r,0xA28A72,x,y,-2.99,2.27,0.12,0.60,bevel:0.025)
                for j in 0..<(bay+level == 2 ? 5 : 7) {
                    let h=0.43+0.27*abs(sin(Float(j+bay*3+level)*2.16))
                    let px=x-0.92+Float(j)*0.255
                    let tone:UInt32 = [0x82708E,0xCB9D71,0x699B94,0xA66967][(j+level+bay)%4]
                    let book=box(r,tone,px,y+0.07+h/2,-2.84,0.20,CGFloat(h),0.37,bevel:0.016)
                    book.eulerAngles.z = j == 6 ? -0.16 : 0
                    box(r,0xDFC596,px,y+0.21,-2.645,0.14,0.045,0.016,bevel:0)
                }
            }
            box(r,0x75645E,x-1.12,1.72,-2.95,0.13,3.45,0.64)
        }
        for side: Float in [-1,1] {
            let x=side*3.23
            tendril(r,0xBDB3A1,points:[[x,0.30,-2.97],[x-side*0.12,2.02,-3.05],[x-side*0.35,3.58,-3.10]],radii:[0.38,0.24,0.19])
            let cap=oval(r,side < 0 ? 0x655375 : 0x817194,x-side*0.25,3.67,-3.15,1.65,0.54,1.25)
            cap.eulerAngles.z=side*0.10
            for j in 0..<7 {
                let a=Float(j)*0.45
                beam(r,0xC3B09D,[x-side*0.25,3.28,-3.12],[x-side*0.25+cos(a)*1.33,3.51,-3.12+sin(a)*1.02],0.029)
            }
        }
        for x:Float in [-0.08,0.49] { beam(r,0xAC895F,[x,0.49,-1.96],[x,3.35,-2.92],0.055) }
        for j in 0..<8 {
            let t=Float(j)/8
            beam(r,0xBA9B72,[-0.08,0.65+t*2.84,-2.00-t*0.96],[0.49,0.65+t*2.84,-2.00-t*0.96],0.039)
        }
        // A reader left a folio open on a mushroom lectern.
        let desk=SCNNode(); desk.simdPosition=[1.70,0.2,0.28]; r.addChildNode(desk)
        farmDrum(desk,0x8E7869,at:[0,0.40,0],base:0.21,top:0.14,height:0.76)
        let top=box(desk,0x886E65,0,0.77,0,0.91,0.085,0.56,bevel:0.035)
        top.eulerAngles.x = 0.18
        for side:Float in [-1,1] {
            let page=box(desk,0xE5CDA5,side*0.19,0.856,0,0.39,0.036,0.43,bevel:0.016)
            page.eulerAngles = .init(0.18,0,side*0.13)
        }
        placeRelic(.yurt,in:r,at:[-3.20,0.22,0.60],scale:0.70)
    }

    private func buriedOrrery(_ r: SCNNode) {
        let brass: UInt32 = 0xBF8D48
        // A half-buried arcade surrounds the astronomer's instrument.
        for (i,x) in [Float(-3.25),-1.58,0.12,1.84,3.35].enumerated() {
            let z = -3.22+abs(x)*0.20, h:Float = [2.05,3.04,3.18,2.70,1.52][i]
            farmDrum(r,0xAC7955,at:[x,0.14,z],base:0.50,top:0.46,height:0.55,sides:8)
            farmDrum(r,0xCB9C71,at:[x,h*0.5+0.25,z],base:0.35,top:0.28,height:h,sides:8)
            box(r,0xE0B481,x,h+0.27,z,0.83,0.21,0.82)
            if i == 1 || i == 2 {
                let lintel=box(r,0xC09066,x+0.84,h+0.44,z-0.04,1.86,0.27,0.7)
                lintel.eulerAngles.z = i == 1 ? 0.07 : -0.21
            }
        }
        let center = SIMD3<Float>(-0.93,1.55,-2.16)
        farmDrum(r,0x816651,at:[center.x,0.37,center.z],base:0.96,top:0.71,height:0.54)
        farmDrum(r,brass,at:[center.x,0.78,center.z],base:0.46,top:0.21,height:0.60)
        for (i,angle) in [Float(0.28),0.93,1.53].enumerated() {
            let ring=hoop(r,i == 2 ? 0xE6B65A : brass,CGFloat(1.32-Float(i)*0.16),0.052,center.x,center.y,center.z)
            ring.eulerAngles = .init(angle,Float(i)*0.50,Float(i)*0.72)
        }
        oval(r,0x77C9D4,center.x,center.y,center.z,0.44,0.44,0.44,gloss:true)
        beam(r,brass,center,center+[1.09,0.49,0.22],0.029)
        oval(r,0xEDD197,center.x+1.09,center.y+0.49,center.z+0.22,0.19,0.19,0.19,glow:true)
        for radius: CGFloat in [0.73,1.83,2.04] { hoop(r,brass,radius,0.022,-0.16,0.145,0.12) }
        for i in 0..<24 {
            let a=Float(i)*Float.pi/12, d=SIMD3<Float>(cos(a),0,sin(a)), p=SIMD3<Float>(-0.16,0.152,0.12)
            beam(r,0x996C46,p+d*1.83,p+d*(i%3 == 0 ? 1.52 : 1.69),i%3 == 0 ? 0.031 : 0.018)
        }
    }

    private func bankedKiln(_ r: SCNNode) {
        let kiln=SCNNode(); kiln.simdPosition=[0.20,0,-3.02]; r.addChildNode(kiln)
        let vault: [SIMD2<Float>] = [[-2.18,-0.36],[-2.18,1.50],[-1.62,2.43],[-0.77,2.90],[0.76,2.90],[1.62,2.43],[2.18,1.54],[2.18,-0.36]]
        panel(kiln,vault,0x6F4951,1.35,.zero)
        panel(kiln,[[-1.30,0.41],[-1.30,1.34],[-0.87,1.97],[-0.31,2.23],[0.35,2.23],[0.89,1.94],[1.30,1.32],[1.30,0.41]],0x332736,0.10,[0,0,0.72])
        for row in 0..<3 {
            let y=0.53+Float(row)*0.44
            for side:Float in [-1,1] {
                let x=side*(1.82+0.025*Float(row))
                box(kiln,row%2 == 0 ? 0x855C57 : 0x92635C,x,y,0.69,0.46,0.33,0.09,bevel:0.027)
            }
        }
        for i in 0...8 {
            let a=Float(i)*Float.pi/8
            let brick=box(kiln,i%2 == 0 ? 0xA36F60 : 0xBD896C,cos(a)*1.48,1.13+sin(a)*1.30,0.72,0.50,0.38,0.45,bevel:0.045)
            brick.eulerAngles.z=a+Float.pi/2
        }
        for i in 0..<6 {
            let x=Float(i)*0.37-0.93, h=0.54+0.29*cos(Float(i)*3.19)
            panel(kiln,[[-0.20,0],[-0.19,0.35],[-0.02,h],[0.08,h*0.52],[0.20,h*0.71],[0.19,0]],i%2 == 0 ? 0xFFAE53 : 0xED7548,0.13,[x,0.66,0.79])
        }
        for i in -3...3 {
            let x=Float(i)*0.32
            beam(kiln,0x4E4146,[x,0.59,0.98],[x,1.44,0.96],0.039)
        }
        for (x,h): (Float,Float) in [(-1.45,3.8),(0.94,4.55)] {
            farmDrum(kiln,0x65505A,at:[x,h*0.5,-0.32],base:0.50,top:0.33,height:h,sides:8)
            for y:Float in [h-1,h-0.33,h] { farmDrum(kiln,0x8B7069,at:[x,y,-0.32],base:0.43,top:0.43,height:0.14,sides:8) }
            farmDrum(kiln,0x342F3B,at:[x,h+0.076,-0.32],base:0.28,top:0.28,height:0.012,sides:8)
        }
        for x:Float in [1.72,3.63] {
            for z:Float in [-1.18,-0.48] { box(r,0x61474A,x,0.42,z,0.14,1.38,0.16) }
        }
        box(r,0x8C6C5A,2.67,1.05,-0.82,2.23,0.16,1.02)
        for j in 0..<4 {
            let x=1.91+Float(j)*0.49
            farmDrum(r,0xB77759,at:[x,1.30,-0.80],base:0.15,top:0.21,height:0.37)
            hoop(r,0xD79A71,0.20,0.030,x,1.49,-0.80)
        }
    }

    private func reedkeeperHut(_ r: SCNNode, _ layout: HideawayLayout) {
        var mud = PlanetGarden()
        mud.rings([-0.12,-1.03,0.12],[4.82,0.55,4.03],[(0.76,0,0x4F5245),(0.95,0.44,0x6D6E54),
                  (1,0.78,0x838264),(0.96,1,0x5C7663),(0.84,0.86,0x55766A)],sides:30)
        node(mud.mesh.geometry(),0xFFFFFF,on:r)
        oval(r,0x426C63,-0.12,-0.53,0.12,4.65,0.12,3.94,gloss:true)
        for row in [layout.sections[0],layout.sections[1],layout.sections[4],layout.sections[5]] {
            for u:Float in [0.07,0.93] {
                let p=row.at(u)
                beam(r,0x6B5947,[p.x,-0.63,p.z],p,0.11)
            }
        }
        // Open porch and woven back wall, with a thatched gable above the cache.
        let hut=SCNNode(); hut.simdPosition=[-1.56,0.78,-2.72]; r.addChildNode(hut)
        for x:Float in [-2.06,2.06] {
            for z:Float in [-0.85,0.71] { beam(hut,0x74583E,[x,0,z],[x,2.00,z],0.105) }
            beam(hut,0x947448,[x,1.93,-0.89],[x,1.93,0.86],0.10)
        }
        for i in 0..<22 {
            let x=Float(i)*0.19-1.95
            beam(hut,i%4 == 0 ? 0xC0A16A : 0xAF925F,[x,0,-0.8],[x,1.89,-0.8],0.092)
        }
        for y:Float in [0.33,0.72,1.13,1.55] { beam(hut,0x7B6F4D,[-2.01,y,-0.69],[2.01,y,-0.69],0.029) }
        for sign:Float in [-1,1] {
            let roof=box(hut,0x9D8756,sign*1.14,2.32,-0.10,2.62,0.20,2.68,bevel:0.06)
            roof.eulerAngles.z = -sign*0.38
            for j in 0..<19 {
                let z = Float(j)*0.145-1.40
                beam(hut,j%3 == 0 ? 0xCFB779 : 0xBAA46C,[0,2.91,z],[sign*(2.35+0.07*cos(Float(j)*2)),1.91,z+0.03],0.067)
            }
        }
        placeRelic(.space,in:hut,at:[1.1,0,-0.44],scale:0.83)
        for (x,z): (Float,Float) in [(-3.6,0.2),(-2.9,1.8),(3.25,-1),(2.52,-2.25)] {
            for i in 0..<7 {
                let t=Float(i)*2.40, h=0.86+0.53*abs(cos(t))
                let p=SIMD3<Float>(x+0.28*cos(t),-0.42,z+0.25*sin(t)), tip=p+[cos(t)*0.24,h,0]
                beam(r,0x8D995F,p,tip,0.035)
                oval(r,0xBAA56D,tip.x,tip.y,tip.z,0.055,0.17,0.055)
            }
        }
    }

    private func moonAttic(_ r: SCNNode) {
        let back: [SIMD2<Float>] = [[-3.8,0],[-3.8,1.67],[0,4.62],[3.63,1.67],[3.63,0]]
        panel(r,back,0x76637F,0.27,[0,0.43,-2.94])
        for i in 0..<12 {
            let x=Float(i)*0.60-3.34
            let h=4.31-abs(x)*0.78
            box(r,i%2 == 0 ? 0x8C758F : 0x957E96,x,0.45+h/2,-2.76,0.56,CGFloat(h),0.06,bevel:0.015)
        }
        for z:Float in [-2.62,0.80] {
            for side:Float in [-1,1] {
                let x=side*3.61
                beam(r,0x755949,[x,0.35,z],[x,2.12,z],0.13)
                beam(r,0x8E6B55,[x,2.12,z],[0,4.96,z],0.16)
                beam(r,0xB58A67,[x,1.57,z],[x-side*0.85,2.75,z],0.08)
                beam(r,0x987659,[x,2.12,-2.62],[x,2.12,0.80],0.097)
            }
        }
        beam(r,0xA78160,[0,4.95,-2.85],[0,4.95,1.02],0.12)
        let port=oval(r,0x393C63,0.72,2.60,-2.70,0.84,0.84,0.105)
        let rim=hoop(r,0xCAB18B,0.87,0.097,0.72,2.60,-2.55)
        rim.eulerAngles.x = .pi/2
        oval(port,0xFFE8AF,-0.18,0.02,0.94,0.47,0.48,0.22,glow:true)
        oval(port,0x393C63,0.02,0.14,1.18,0.44,0.45,0.20)
        placeRelic(.dream,in:r,at:[-2.20,0.52,-2.28],scale:1.03)
        box(r,0x98796A,2.64,0.80,-2.08,1.01,0.65,0.76)
        for i in 0..<3 {
            let y=1.15+Float(i)*0.11
            let blanket=box(r,[0xA8B4BC,0xC9A3AA,0xC7B89B][i],2.63,y,-2.06,1.09,0.13,0.79,bevel:0.055)
            blanket.eulerAngles.y=Float(i-1)*0.06
        }
        for i in 0..<4 {
            let x=Float(i)*0.58-0.85, len=0.36+0.34*abs(sin(Float(i)*1.41)), y=4.80-abs(x)*0.78
            beam(r,0xCFB386,[x,y,0.74],[x,y-len,0.74],0.018)
            panel(r,[[0,0.22],[0.06,0.04],[0.23,0], [0.06,-0.06],[0,-0.22],[-0.06,-0.06],[-0.23,0],[-0.06,0.04]],0xF7D189,0.08,[x,y-len-0.16,0.74],bevel:0.01)
        }
    }

    private func saltOrgan(_ r: SCNNode) {
        // Twin banks of hollow pipes flank a keyboard cut into the salt.
        oval(r,0xB96E7A,0,-0.57,0,4.55,0.14,3.55,gloss:true)
        for side: Float in [-1,1] {
            for i in 0..<3 {
                let x=side*(2.15+Float(i)*0.64)
                box(r,i%2 == 0 ? 0xDECFBF : 0xE9D9C5,x,-0.41,1.04,0.55,0.13,1.35,bevel:0.045)
                box(r,0xBA8B94,x,-0.333,1.04,0.41,0.045,1.13,bevel:0.027)
            }
        }
        for side:Float in [-1,1] {
            for j in 0..<6 {
                let x=side*(0.48+Float(j)*0.56), h=2.05+Float(j)*0.34, z = -2.98+Float(j)*0.10
                let color:UInt32 = j%2 == 0 ? 0xCBD5D5 : 0xAABEC6
                farmDrum(r,color,at:[x,0.63+h/2,z],base:0.255,top:0.255,height:h,sides:8)
                farmDrum(r,0xF3E7D3,at:[x,h+0.62,z],base:0.29,top:0.29,height:0.11,sides:8)
                farmDrum(r,0x636879,at:[x,h+0.684,z],base:0.184,top:0.184,height:0.025,sides:8)
                box(r,0x806976,x,1.52+Float(j)*0.07,z+0.248,0.21,0.11,0.04,bevel:0.014)
                farmDrum(r,0xC19191,at:[x,1.32,z],base:0.266,top:0.266,height:0.11,sides:8)
            }
        }
        box(r,0x947582,0,0.93,-2.15,2.38,0.68,0.91)
        box(r,0xCFBCAD,0,1.32,-2.02,2.55,0.14,1.04)
        for i in 0..<12 {
            let x=Float(i)*0.187-1.03
            box(r,0xF2E8D8,x,1.42,-1.87,0.17,0.085,0.57,bevel:0.018)
            if ![2,6,9,11].contains(i) { box(r,0x725D71,x+0.09,1.50,-1.99,0.093,0.10,0.29,bevel:0.015) }
        }
        for side:Float in [-1,1] {
            for j in 0..<4 {
                let x=side*(2.17+Float(j)*0.41), z=0.35+Float(j%2)*0.5
                let h=Float(j+1)*0.26
                let column=box(r,j%2 == 0 ? 0xC9D5D7 : 0xE6DCCE,x,h*0.5-0.52,z,0.51,CGFloat(h),0.52,bevel:0.025)
                column.eulerAngles.y=0.23
            }
        }
    }

    private func bobbinLoom(_ r: SCNNode, _ layout: HideawayLayout) {
        let wood:UInt32 = 0x9A6D58
        let loom=SCNNode(); loom.simdPosition=[0.35,0.45,-2.97]; r.addChildNode(loom)
        for x:Float in [-2.22,2.22] {
            box(loom,wood,x,1.63,0,0.25,3.24,0.30)
            box(loom,0xC29772,x,0.1,0,0.54,0.20,1.20)
            oval(loom,0xC8A37A,x,3.30,0,0.19,0.21,0.19)
        }
        for y:Float in [0.24,3.06] { beam(loom,0xBE906D,[-2.42,y,0],[2.42,y,0],0.14) }
        for i in 0..<29 {
            let x=Float(i)*0.142-2.0
            beam(loom,0xE7C6A4,[x,0.29,0.02],[x,3.03,0.02],0.027)
        }
        let yarn: [UInt32] = [0xBE7494,0xEBA786,0xEBC78E,0x8EB9AA,0x927BA5]
        for row in 0..<15 {
            let y = 0.4+Float(row)*0.136
            for col in 0..<11 {
                let x=Float(col)*0.37-1.85
                let chevron=(row+abs(col-5))/3
                box(loom,yarn[chevron%5],x,y,0.11,0.365,0.15,0.115,bevel:0.048)
            }
        }
        let shuttle=panel(loom,[[-0.70,0],[-0.37,0.15],[0.48,0.12],[0.78,0],[0.38,-0.11],[-0.4,-0.11]],0xA77A5D,0.16,[0.35,2.36,0.17])
        shuttle.eulerAngles.z=0.17
        tendril(loom,0xDBA37F,points:[[0.88,2.4,0.2],[1.52,2.15,0.38],[2.20,2.2,0.4],[2.73,1.45,0.55],[3.23,0.35,0.77]],radii:[0.036,0.037,0.038,0.037,0.035])
        placeRelic(.tuft,in:r,at:[-3.16,0.22,-0.16],scale:1.37)
        let edge=layout.sections.last!
        for i in 0..<23 {
            let p=edge.at(Float(i)/22)
            let length=0.29+0.13*abs(cos(Float(i)*2))
            tendril(r,yarn[(i/3)%5],points:[p,p+[0,-0.06,0.13],p+[0.03,-length,0.22]],radii:[0.044,0.045,0.037])
        }
    }

    private func glassSanctum(_ r: SCNNode, _ layout: HideawayLayout) {
        let portal=SCNNode(); portal.simdPosition=[1.53,0.65,-3.07]; r.addChildNode(portal)
        let wing: [SIMD2<Float>] = [[-1.85,0],[-1.77,2.11],[-0.47,3.53],[-0.10,3.33],[-1.30,1.86],[-1.34,0]]
        for side:Float in [-1,1] {
            let wingNode=panel(portal,wing,side < 0 ? 0x877AA6 : 0x685C90,0.57,[side*0.12,side < 0 ? 0.22 : 0,0])
            wingNode.simdScale.x = side
            let line=wingNode.simdPosition+[0,0,0.31]
            beam(portal,0x92D9CF,line+[-side*1.57,0.19,0],line+[-side*1.53,1.98,0],0.042)
            beam(portal,0x92D9CF,line+[-side*1.53,1.98,0],line+[-side*0.32,3.31,0],0.042)
        }
        panel(portal,[[-1.12,0],[-1.11,1.80],[-0.04,3.08],[0.93,1.93],[1.10,0]],0x373651,0.12,[0,0,-0.20])
        for j in 0..<3 {
            let x=Float(j-1)*0.49
            panel(portal,[[0,0.63],[0.19,0.02],[-0.03,-0.48],[-0.22,0.03]],j == 1 ? 0x9BEBDE : 0xB3A2D3,0.12,[x,1.48+0.39*cos(x*4),0.14])
        }
        let bridge = layout.sections[3...4]
        for u:Float in [0.035,0.965] {
            let a=bridge.first!.at(u), b=bridge.last!.at(u)
            beam(r,0x98EBDF,a+[0,0.015,0],b+[0,0.015,0],0.027)
        }
        for (x,y,z,h): (Float,Float,Float,Float) in [(-3.25,-0.8,-1.8,2.32),(-2.46,-0.95,-2.29,1.66),
                                                      (3.38,-0.77,0.62,2.05),(2.81,-0.72,1.28,1.05)] {
            crystal(r,0xA295CF,x,y,z,h,lean:x*0.10,width:1.55)
        }
        for i in 0..<4 {
            let x=Float(i)*1.03-2.16
            let shard=panel(r,[[-0.32,0.04],[0.28,0.28],[0.39,0.05],[0,-0.70]],i%2 == 0 ? 0x77729F : 0x8C7BA8,0.61,[x,-0.77-0.31*sin(x),0.13-x*0.21])
            shard.eulerAngles.y = Float(i)*0.74
        }
    }
}

extension RanchArt {
    func lightHideaway(_ home: Habitat, in root: SCNNode, reducedMotion: Bool) {
        let source: SIMD3<Float> = switch home {
        case .cave: [0,2.28,-1.95]
        case .forest: [1.5,0.75,0.35]
        case .yurt: [-2.80,2.2,-1.78]
        case .apartment: [-0.93,1.7,-2.1]
        case .yacht: [0.25,1.35,-1.90]
        case .space: [-1.4,2.5,-1.8]
        case .dream: [0.72,2.60,-2.30]
        case .saltern: [0,1.72,-1.6]
        case .tuft: [0,2.5,-1.25]
        case .rift: [1.4,2.5,-2.70]
        }
        let glow = SCNLight()
        glow.type = .omni; glow.color = pigment(home.secret.light); glow.intensity = home == .yacht ? 520 : 320
        glow.attenuationStartDistance = 0.25; glow.attenuationEndDistance = 5.3
        let lamp=SCNNode(); lamp.light=glow; lamp.simdPosition=source; root.addChildNode(lamp)

        switch home {
        case .forest:
            let wash=hoop(root,0xAFDFCD,0.64,0.024,1.60,0.024,0.16)
            wash.simdScale.z=0.58
            if !reducedMotion {
                let spread=SCNAction.scale(by:1.82,duration:2.8)
                wash.runAction(.repeatForever(.sequence([.group([spread,.fadeOut(duration:2.8)]),.run { n in
                    n.simdScale=[1,1,0.58]; n.opacity=1
                }])))
            }
        case .apartment:
            let orbit=SCNNode(); orbit.simdPosition=[-0.93,1.55,-2.16]
            let axis=SCNNode(); axis.eulerAngles.z=0.38; orbit.addChildNode(axis); root.addChildNode(orbit)
            oval(axis,0xEAC582,1.24,0,0,0.14,0.14,0.14,glow:true)
            if !reducedMotion { axis.runAction(.repeatForever(.rotateBy(x:0,y:.pi*2,z:0,duration:17))) }
        case .space:
            let chain=SCNNode(); chain.simdPosition=[0.04,2.74,-1.93]; root.addChildNode(chain)
            beam(chain,0x695C48,[0,0,0],[0,-0.43,0],0.023)
            farmDrum(chain,0xE7D891,at:[0,-0.59,0],base:0.15,top:0.13,height:0.29,sides:6,lit:true)
            farmDrum(chain,0x796648,at:[0,-0.42,0],base:0.20,top:0.06,height:0.12,sides:6)
            if !reducedMotion {
                let sway=SCNAction.rotateBy(x:0,y:0,z:0.13,duration:2.1); sway.timingMode = .easeInEaseOut
                chain.eulerAngles.z = -0.065; chain.runAction(.repeatForever(.sequence([sway,sway.reversed()])))
            }
        case .cave,.yurt,.yacht,.rift:
            for i in 0..<(home == .yacht ? 7 : 5) {
                let t = Float(i)*2.4
                let p=source+[cos(t)*(home == .yacht ? 0.68 : 1.15),0.13+0.31*sin(t),sin(t)*0.35]
                let mote=oval(root,home.secret.light,p.x,p.y,p.z,0.033,0.049,0.033,glow:true)
                if !reducedMotion {
                    let time=1.4+0.13*Double(i), rise=SCNAction.moveBy(x:0.07,y:home == .yacht ? 0.91 : 0.33,z:0.08,duration:time)
                    mote.runAction(.repeatForever(.sequence([.wait(duration:Double(i)*0.17),.group([rise,.fadeOut(duration:time)]),
                                                            .run { n in n.simdPosition=p; n.opacity=1 }])))
                }
            }
        case .dream,.saltern,.tuft: break
        }
    }
}
