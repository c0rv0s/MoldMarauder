import SceneKit

extension Habitat {
    var hasDistinctTerrain: Bool { self != .cave && self != .dream }

    func groundInk(_ p: TrailPoint, height h: Float, area: TrailArea, grain: Float) -> UInt32 {
        let c = planetColors
        switch self {
        case .saltern:
            let bank = min(1,abs(area.poolFraction(at:p)-1)*2.5)
            return blendPigments(0xE4BBC0,blendPigments(0xDAE3EC,0xFFF5E1,grain),0.30+0.70*bank)
        case .tuft:
            let ribbon = p.x*0.19+p.y*0.105+0.93*sin(p.y*0.17)+0.45*cos(p.x*0.20)
            let shades: [UInt32] = [0xF0A8BC,0xF2C788,0xBBD3B8,0x9CBFD2,0xCA9DCB,0xE791B7]
            let phase = (ribbon+48).truncatingRemainder(dividingBy:6)
            let i = Int(floor(phase)), t = phase-Float(i)
            return blendPigments(shades[(i%6+6)%6],shades[((i+1)%6+6)%6],t*t*(3-2*t))
        case .forest:
            let band = 0.5+0.5*sin(h*10.5+p.x*0.12+0.53*cos(p.y*0.39))
            return blendPigments(blendPigments(0xA94634,0xE28B56,0.35+0.5*grain),0xF4BE83,0.37*pow(band,5))
        case .yurt:
            return blendPigments(0x305950,0x82AC76,grain*0.51+0.32*max(0,sin(h*3+p.y*0.22)))
        case .apartment:
            let ripple = 0.5+0.5*sin(p.x*3.9+p.y*0.98+0.94*sin(p.y*0.74))
            let sand = blendPigments(0xD99A46,0xFFE097,0.25+0.52*grain+0.12*ripple)
            if area.hasCreek {
                let channel = area.creek(at:p.x), bank = abs(p.y-channel.center)-channel.width
                let oasis = max(0,1-abs(p.x+7)/5)*max(0,1-abs(bank)/1.4)
                return blendPigments(sand,0x86AD65,oasis*0.82)
            }
            return sand
        case .yacht:
            let seam = max(0,1-abs(sin(p.x*0.77+0.65*sin(p.y*0.83)+p.y*0.32))*11)
            return blendPigments(blendPigments(0x493A45,0x926056,grain*0.82),0xFD773E,seam*0.64)
        case .rift:
            let seam = max(0,1-abs(sin(p.x*0.48+p.y*0.28+1.1*sin(p.y*0.65)+0.4*cos(p.x)))*9)
            let stone = blendPigments(blendPigments(0x513B75,0x926DAD,grain*0.82),0xB5A4EF,seam*0.38)
            let crown = area.id == TrailMap.riftSummit
            let crest = area.center.y + TrailMap.riftCrestOffset.y
            let runout = crown ? min(1, max(0, (p.y - crest + 2.4) * 0.50))
                : area.id == 0 ? min(1, max(0, (p.y - TrailMap.ranchCenter.y + 4.2) * 0.65),
                                     max(0, (TrailMap.ranchCenter.y + 6.1 - p.y) * 0.65)) : 0
            let width = (crown ? Float(1.68) : 1.48) + 0.14 * sin(p.y * 0.91)
            let edge = min(1, max(0, (width - abs(p.x)) * 2.2))
            let gravel = blendPigments(0xAC9FBD, 0xCEC0D3, grain)
            return blendPigments(stone, gravel, runout * edge * (0.71 + 0.17 * grain))
        case .space: return blendPigments(0x495C42,0x9DA661,0.22+0.57*grain)
        case .cave, .dream:
            let drift = 0.5+0.26*sin(p.x*0.36+p.y*0.17)+0.24*cos(p.y*0.55-p.x*0.13)
            let meadow = blendPigments(c.grass,self == .cave ? 0x78AD63 : 0xA79DC7,0.12+0.54*drift)
            var sod = blendPigments(meadow,self == .cave ? 0xCDDC88 : 0xD5B9C9,grain*0.24)
            if area.hasCreek {
                let creek = area.creek(at:p.x)
                let bank = abs(p.y-creek.center)-creek.width
                let damp = max(0,1-abs(bank-0.12)/0.86)
                sod = blendPigments(sod,0xA6AA82,damp*0.65)
                let path = abs(p.x-0.39*sin((p.y-creek.center)*0.58))
                let length = max(0,min(1,(p.y+4)*0.66,(TrailMap.ranchCenter.y+5.8-p.y)*0.65))
                let wear = max(0,min(1,(1.20+0.15*sin(p.y*1.9)-path)*2.4))
                let dirt: UInt32 = self == .cave ? 0xC2A476 : 0xCDBAAA
                sod = blendPigments(sod,dirt,wear*length*min(1,max(0,bank+0.2))*(0.68+grain*0.22))
            }
            return sod
        }
    }
}

extension PlanetGarden {
    // A ring profile gives caps their gills, mesas their strata and calderas a hollow rim.
    mutating func rings(_ center: SIMD3<Float>, _ size: SIMD3<Float>, _ profile: [(Float,Float,UInt32)],
                        sides: Int = 16, rough: Float = 0.07, gills: Bool = false, planted: Bool = false) {
        let start = UInt32(mesh.vertices.count), stride = UInt32(sides+1)
        for (j,ring) in profile.enumerated() {
            let prev = profile[max(j-1,0)], next = profile[min(j+1,profile.count-1)]
            for k in 0...sides {
                let a = Float(k%sides)*2 * .pi/Float(sides), c = cos(a), s = sin(a)
                let irregular = 1+rough*(0.6*sin(3*a+0.8)+0.4*cos(5*a))
                let flute: Float = gills && j == 2 && k%2 == 0 ? -0.086 : 0
                let v = SIMD3<Float>(c*ring.0*irregular,ring.1+flute,s*ring.0*irregular)
                let n = simd_normalize(SIMD3<Float>(c*(next.1-prev.1),prev.0-next.0,s*(next.1-prev.1))/size)
                let tone = gills && j == 2 && k%2 == 0 ? blendPigments(ring.2,0xEAD7A5,0.82) : ring.2
                mesh.vertex(anchor+frame.act((center+size*v)*scale),normal:frame.act(n),u:0,v:0,color:tone)
                if j+1 < profile.count && k<sides {
                    let b = start+UInt32(j)*stride+UInt32(k)
                    mesh.quad(b,b+stride,b+1,b+stride+1)
                }
            }
        }
        if planted { recordFooting(from:start,segments:sides) }
    }

    mutating func ammonite() {
        let center = SIMD3<Float>(0,0.52,0)
        bulb(center,[0.55,0.54,0.19],0xC09471,sides:18,rings:9)
        for face: Float in [-1,1] {
            func coil(_ angle: Float) -> (SIMD3<Float>,Float) {
                let radius = 0.028*exp(angle*0.235)
                let p = center+[cos(angle)*radius,sin(angle)*radius,face*(0.181-0.096*radius)]
                return (p,0.010+0.32*radius)
            }
            for j in 0..<48 {
                let a = Float(j)*0.251
                let (p,r) = coil(a), (q,s) = coil(a+0.251)
                branch(p,q,r,s,j%3 == 0 ? 0xCCAC85 : 0xDEC49A)
                if j >= 23 && j%2 == 0 {
                    let outward = SIMD3<Float>(cos(a),sin(a),face*0.7)
                    branch(p-outward*r*0.47,p+outward*r*0.79,r*0.30,r*0.13,0xAF8B66)
                }
            }
        }
    }

    mutating func fossil(_ variant: Int) {
        let ivory: UInt32 = variant == 0 ? 0xDDB599 : 0xE6C497
        if variant == 1 {
            for k in 0..<7 {
                let a = Float(k)*2.40, h: Float = k == 0 ? 0.92 : 0.44+0.32*abs(sin(a))
                let base = SIMD3<Float>(0.28*cos(a),0,0.17*sin(a))
                rings(base,[0.12,h,0.13],[(0.8,0,0xAA725A),(1.05,0.45,ivory),(0.89,0.95,0xEDCEA2),
                     (0.7,1,0xF4D8B1),(0.52,0.94,0x956D58),(0.34,0.70,0x72534A)],sides:9,planted:true)
            }
            return
        }
        let reefBase: [(Float,Float,UInt32)] = [
            (1.26,-2.8,0xAA785E),(1.17,-2.2,0xC58F70),(1.20,-1.95,0xB17C61),
            (1.04,-1.30,0xD09B76),(1.12,-0.98,0xBA8669),(0.97,-0.65,0xC79572),
            (1,0,0x9B6052),(0.85,0.34,0xD19E74),(0.74,0.55,0xAB7660),(0.63,1,ivory),(0.02,1.03,ivory)]
        rings(.zero,[0.21,0.11,0.17],reefBase,sides:12,planted:true)
        if variant == 2 {
            bough(from:.zero,through:[-0.02,0.12,0],to:[0,0.29,0.01],base:0.093,tip:0.065,bark:ivory)
            func fan(_ ray: Float, _ t: Float) -> SIMD3<Float> {
                let a = (ray-3.5)*0.32+0.08*sin(t*3.2+ray*0.8)
                let fringe = 0.97+0.048*cos(ray*4.0)
                return [sin(a)*0.74*t,0.19+t*(0.28+0.56*cos(a))*fringe,0.085*sin(2.7*a+t*2.3)*t]
            }
            for ray in 0..<7 {
                for row in 0..<4 {
                    let first = UInt32(mesh.vertices.count)
                    let u = Float(ray)+0.5, v = (Float(row)+0.5)*0.22+0.12
                    for i in 0...16 {
                        let a = Float(i%16)*2 * .pi/16
                        let c = cos(a), d = sin(a), edge = 1/max(abs(c),abs(d))
                        let aperture = 0.60+0.09*cos(u*2+v*6+a)
                        let outer = fan(u+0.5*c*edge,v+0.11*d*edge)
                        let rim = fan(u+0.50*c*aperture,v+0.11*d*aperture)
                        let n = simd_normalize(SIMD3<Float>(-0.24*c,-0.24*d,1))
                        let crossSection: [(SIMD3<Float>,SIMD3<Float>,UInt32)] = [
                            (outer+[0,0,0.022],n,ivory),(rim+[0,0,0.012],n,0xEED0AB),
                            (rim-[0,0,0.016],-n,0xB98B75),(outer-[0,0,0.022],-n,0xD3AA88)]
                        for (point,normal,tone) in crossSection {
                            mesh.vertex(anchor+frame.act(point*scale),normal:frame.act(normal),u:0,v:0,color:tone)
                        }
                        if i<16 {
                            let k = first+UInt32(i*4)
                            for face in 0..<3 {
                                let q = k+UInt32(face)
                                mesh.quad(q,q+4,q+1,q+5)
                            }
                            let mid = a + .pi/16, x = cos(mid), y = sin(mid)
                            let border = abs(x)>abs(y) ? (x<0 ? ray == 0 : ray == 6) : (y<0 ? row == 0 : row == 3)
                            if border { mesh.quad(k+3,k+7,k,k+4) }
                        }
                    }
                }
            }
            for ray in 0...7 {
                let p = fan(Float(ray),0.15)
                bough(from:[0,0.19,0],through:[p.x*0.4,0.23,0],to:p,base:0.032,tip:0.020,bark:ivory)
            }
            return
        }
        let trunk = SIMD3<Float>(0.035,0.30,0)
        branch(.zero,trunk,0.12,0.075,ivory)
        for k in 0..<5 {
            let a = Float(k)*2.4
            let d = SIMD3<Float>(0.38*cos(a),0,0.36*sin(a))
            let elbow = trunk+d*0.67+[0,0.15+0.06*cos(a),0]
            let wrist = elbow+d*0.24+[0.04,0.23,0]
            bough(from:trunk,through:elbow+d*0.37,to:wrist,base:0.076,tip:0.036,bark:ivory)
            for j in 1...3 {
                let t = Float(j)*0.19
                let p = elbow+(wrist-elbow)*t+[0,0,0.046-t*0.014]
                bulb(p,[0.014,0.016,0.007],0xA78168,sides:5,rings:2)
            }
            for side: Float in [-1,1] {
                let tip = wrist+[side*0.087,0.17+0.055*cos(a),0.036*sin(a)]
                bough(from:wrist,through:wrist+[side*0.077,0.061,0],to:tip,base:0.035,tip:0.018,bark:0xE6C7A3)
                bulb(tip,[0.024,0.030,0.024],0xF2DBB4,sides:5,rings:2)
            }
        }
    }

    mutating func mycelium(_ v: Int) {
        let caps: [UInt32] = [0x419799,0x9278C0,0xD78491]
        let cap = caps[v%3], stem: UInt32 = 0xC5C6A8
        let top = SIMD3<Float>(0.07,0.73,0)
        bough(from:[0,-0.02,0],through:[-0.08,0.37,0.04],to:top,base:0.123,tip:0.079,bark:stem,plantedEnd:.start)
        rings(top-[0,0.10,0],[0.12,0.12,0.12],[(0.60,0,stem),(0.83,0.69,stem),(1,1,0xDCCBAF)],sides:16)
        let profile: [(Float,Float,UInt32)] = [(0.05,-0.09,stem),(0.22,-0.22,0xAA9F94),(0.73,-0.12,0xAD9FAD),
            (0.98,-0.035,0xE3D1B4),(1,0.02,0xE6D4BE),(0.984,0.08,blendPigments(cap,0xECD5B3,0.55)),
            (0.96,0.12,cap),(0.84,0.35,cap),(0.69,0.53,cap),(0.48,0.63,blendPigments(cap,0xCDE5CE,0.20)),
            (0.30,0.68,blendPigments(cap,0xCDE5CE,0.30)),(0.004,0.73,blendPigments(cap,0xCDE5CE,0.31))]
        rings(top,[0.55,0.39,0.53],profile,sides:48,gills:true)
        for i in 0..<3 {
            let a = Float(i)*2.4
            let loc = SIMD3<Float>(0.12*cos(a),0.25+Float(i)*0.12,0.12*sin(a))
            rings(loc,[0.18,0.086,0.17],profile,sides:20,gills:true)
        }
        for i in 0..<14 {
            let a = Float(i)*2.40, r = 0.18+0.59*Float(i%7)/6
            let c = cos(a), s = sin(a), rim = 1+0.07*(0.6*sin(3*a+0.8)+0.4*cos(5*a))
            let y = r < 0.30 ? 0.73-(r/0.30)*0.05 : r<0.69 ? 0.68-(r-0.30)*0.385 : 0.53-(r-0.69)*1.52
            bulb(top+[c*r*0.55*rim,y*0.39+0.012,s*r*0.53*rim],[0.036+0.006*cos(a),0.017,0.035],
                 v == 1 ? 0xEFC7B5 : 0xBEE4BD,sides:6,rings:3)
        }
    }

    mutating func palm() {
        let crown = SIMD3<Float>(0.17,0.80,0)
        bough(from:[0,-0.02,0],through:[-0.09,0.46,0.048],to:crown,base:0.075,tip:0.035,bark:0xAC8155,plantedEnd:.start)
        for j in 0..<8 {
            let t = Float(j+1)/10, u = 1-t
            let p = SIMD3<Float>(0,-0.02,0)*u*u + SIMD3<Float>(-0.09,0.46,0.048)*(2*u*t) + crown*t*t
            let r = 0.075*u+0.035*t+0.004
            rings(p,[r,0.023,r],[(0.90,-0.34,0xAE865D),(1.02,0.01,0xCAA476),(0.94,0.62,0xB88E61)],sides:12)
        }
        for i in 0..<10 {
            let a = Float(i)*2.40
            let d = SIMD3<Float>(cos(a),0,sin(a)), side = SIMD3<Float>(-d.z,0,d.x)
            let reach: Float = i%3 == 0 ? 0.52 : 0.68
            let rise: Float = i%3 == 0 ? 0.57 : 0.39
            let color: UInt32 = i%2 == 0 ? 0x54A476 : 0x77B572
            let across: [Float] = [-1,-0.55,0,0.55,1]
            // A continuous folded frond has a midrib and deep cuts between the leaflets.
            for face: Float in [1,-1] {
                let first = UInt32(mesh.vertices.count)
                for j in 0...24 {
                    let t = Float(j)/24
                    let mid = crown+d*(reach*t)+[0,rise*t-0.55*t*t,0]
                    let width = (0.003+0.116*pow(max(0,sin(.pi*t)),0.68))*(j%4 == 3 ? 0.36 : 1)
                    for (k,v) in across.enumerated() {
                        let edge = abs(v), p = mid+side*(v*width)+d*(edge*width*0.79)-[0,edge*width*0.54,0]
                        let n = simd_normalize(SIMD3<Float>(0,1,0) + d*((1.10*t-rise)/reach) + side*v*0.57)
                        let ink = blendPigments(color,0xD5DB88,k == 2 ? 0.42 : 0.09+0.15*t)
                        let shell = p+n*((face-1)*width*0.028)
                        let tint = face>0 ? ink : blendPigments(ink,0x447660,0.24)
                        mesh.vertex(anchor+frame.act(shell*scale),normal:frame.act(n*face),u:0,v:0,color:tint)
                        if j<24 && k<4 {
                            let q = first+UInt32(j*5+k)
                            if face > 0 { mesh.quad(q,q+1,q+5,q+6) }
                            else { mesh.quad(q,q+5,q+1,q+6) }
                        }
                    }
                }
            }
        }
        for k in 0..<3 {
            let a = Float(k)*2.2
            let p = crown+[0.076*cos(a),-0.044,0.076*sin(a)]
            bulb(p,[0.054,0.071,0.052],k == 0 ? 0xCA9E5F : 0xA48052,sides:10,rings:6)
        }
    }

    mutating func basalt(_ vent: Bool) {
        if vent {
            rings(.zero,[0.72,1,0.68],[(1,0,0x5B4145),(0.81,0.16,0x76534E),(0.70,0.28,0x604045),
                (0.38,0.72,0x60464F),(0.30,0.88,0x9B574B),(0.25,0.93,0xF18B51),(0.19,0.80,0xFE934C),(0.004,0.79,0xFFCA55)],sides:17,rough:0.16,planted:true)
        } else {
            for i in 0..<7 {
                let a = Float(i)*2.4, h: Float = i == 0 ? 0.88 : 0.32+0.34*abs(sin(a))
                let p = SIMD3<Float>(0.23*cos(a),0,0.22*sin(a))
                rings(p,[0.15,h,0.15],[(1,0,0x534653),(1.0,0.68,0x5E5364),(0.91,0.97,0x777080),(0.003,1,0x897879)],sides:6,rough:0.04,planted:true)
            }
        }
    }

    mutating func cypress(_ v: Int) {
        let bark: UInt32 = 0x816D56
        for k in 0..<6 {
            let a = Float(k)*1.047
            let foot = SIMD3<Float>(cos(a)*0.24,0,sin(a)*0.24)
            bough(from:[0.02,0.39,0],through:foot*0.37+[0,0.07,0],to:foot-[0,0.018,0],
                  base:0.080,tip:0.032,bark:bark,plantedEnd:.tip)
            rings(foot*1.3,[0.036,0.13,0.039],[(1,0,bark),(0.73,0.46,bark),(0.36,0.84,bark),(0.01,1,bark)],sides:9,planted:true)
        }
        bough(from:[0.02,0.05,0],through:[-0.044,0.44,0.07],to:[0,0.81,0],base:0.103,tip:0.037,bark:bark,plantedEnd:.start)
        let willow: UInt32 = v%2 == 0 ? 0x628D69 : 0x719568
        leafSkirt(at:[0.012,0.82,0],size:[0.35,0.18,0.31],petals:8,turn:1.7,tone:willow,highlight:0xB8C787,droop:0.34)
        for k in 0..<4 {
            let a = Float(k)*2.40, d = SIMD3<Float>(cos(a),0,sin(a))
            let p = d*0.23+[0,0.65+0.10*cos(a),0]
            bough(from:[0,0.40,0],through:d*0.19+[0,0.45,0],to:p+[0,0.06,0],base:0.050,tip:0.021,bark:bark)
            leafSkirt(at:p,size:[0.275,0.15,0.24],petals:6,turn:a,tone:willow,highlight:0xA4B883,droop:0.52)
            for j in 0..<3 {
                let start = p + d*(0.105+Float(j)*0.045)
                let end = start+[0.025,-0.22-0.11*cos(a+Float(j)),0.025]
                branch(start,end,0.011,0.002,0x849B76)
                let swing = SIMD3<Float>(-d.z,0,d.x)*0.055
                leaf(from:start,to:end+swing,width:0.021,tone:0x93AB80)
                leaf(from:(start+end)*0.5,to:end-swing-[0,0.048,0],width:0.024,tone:0x779977)
            }
        }
    }

    mutating func silhouette(_ habitat: Habitat, height: Float, variant: Int, leaves: UInt32, flower: UInt32) {
        let original = scale
        scale *= height
        defer { scale = original }
        switch habitat {
        case .saltern: fanTree(variant)
        case .tuft: velvetSpire(variant)
        case .forest: fossil(variant)
        case .yurt: mycelium(variant)
        case .apartment: palm()
        case .yacht: basalt(variant != 0)
        case .rift: dreamColumns(variant)
        case .space: cypress(variant)
        case .cave, .dream: woodlandTree(variant,leaves:leaves,flower:flower,orchard:habitat == .dream)
        }
    }
}

extension PlanetGarden {
    mutating func isletLandmark(_ habitat: Habitat, variant: Int) {
        let tones = habitat.planetColors
        switch (habitat,variant) {
        case (.apartment,2):
            // Wind wears the softer rock below the pale cap first.
            rings(.zero,[0.39,1.05,0.29],[(0.92,-0.03,0xA96742),(1,0.12,0xB97C4B),
                (0.67,0.23,0xE2A768),(0.49,0.44,0xBE7952),(0.43,0.61,0xC98C5D),
                (0.57,0.69,0xD79C68),(1.10,0.73,0xAD6946),(1.17,0.83,0xDC9C63),
                (1.08,0.88,0xF0C183),(0.76,0.96,0xF8D397),(0.02,1,0xE8B97C)],
                sides:12,rough:0.16,planted:true)
        case (.apartment,1):
            undergrowth(.apartment,variant:0,flower:tones.blossom,leafColor:tones.leaf)
            let tip = SIMD3<Float>(0.09,0.91,0)
            branch(.zero,tip,0.042,0.018,0x928453,planted:true)
            for i in 0..<6 {
                let a = Float(i)*2.40
                let stem = tip*(0.59+0.065*Float(i)), bud = stem+[0.16*cos(a),0.08,0.16*sin(a)]
                branch(stem,bud,0.019,0.011,0x9C8852)
                bulb(bud,[0.07,0.10,0.07],i%2 == 0 ? 0xF2B657 : 0xDE8050)
            }
        case (.forest,1): ammonite()
        case (.cave,0): cap(1,tone:tones.blossom)
        case (.space,1): undergrowth(.space,variant:1,flower:tones.blossom,leafColor:tones.leaf)
        case (.yacht,1): obsidian(2)
        case (.rift,0): obsidian(0)
        default: silhouette(habitat,height:1,variant:variant,leaves:tones.leaf,flower:tones.blossom)
        }
    }

    mutating func obsidian(_ variant: Int) {
        for i in 0..<(3+variant%3) {
            let a = Float(i)*2.4, h: Float = i==0 ? 1.0 : 0.36+0.34*abs(sin(a))
            let p = SIMD3<Float>(cos(a)*0.14,0,sin(a)*0.14)
            rings(p,[0.16,h,0.14],[(1,0,0x352F46),(0.86,0.54,0x504561),(0.62,0.68,0x85709B),
                (0.58,0.71,0xAD84B8),(0.40,0.91,0x554966),(0.004,1,0xD5A0DE)],sides:5,rough:0.17,planted:true)
        }
    }

    mutating func reefDebris(_ variant: Int, on area: TrailArea, at point: TrailPoint) {
        if variant.isMultiple(of:2) {
            var last = SIMD3<Float>(0,0.10,0)
            for j in 1...18 {
                let t = Float(j)*0.50, r = Float(j)*0.014
                let p = SIMD3<Float>(r*cos(t),0.11+r*0.56*sin(t),r*sin(t))
                branch(last,p,0.039+0.006*Float(j),0.043+0.006*Float(j),j%3 == 0 ? 0xEDC9A0 : 0xBC9279)
                last = p
            }
        } else {
            let size = SIMD3<Float>(0.62,0.58,0.46)
            let roughness: Float = 0.21
            guard seatRock(on:area,at:point,radius:size.x*(1+roughness)) else { return }
            rings(.zero,size,[(1,0,0xB86348),(0.91,0.34,0xD88960),(0.73,0.41,0xAD604B),
                  (0.72,0.78,0xD78454),(0.59,0.95,0xE7A56A),(0.01,1,0xEFBA82)],sides:8,rough:roughness,planted:true)
        }
    }

    mutating func undergrowth(_ habitat: Habitat, variant: Int, flower: UInt32, leafColor: UInt32) {
        switch habitat {
        case .saltern:
            if variant.isMultiple(of:2) {
                for i in 0..<4 {
                    let a = Float(i)*2.4
                    rings([0.23*cos(a),0,0.22*sin(a)],[0.19,0.12+0.09*Float(i),0.18],
                          [(1,0,0xD4CBCA),(1,0.86,0xEBE7DB),(0.83,1,0xFFF6E6),(0.01,1.01,0xFFF6E6)],sides:4,rough:0,planted:true)
                }
            } else { bulb([0,0.14,0],[0.47,0.23,0.40],0xC93B53,sides:10,rings:4) }
        case .tuft:
            let pile: [UInt32] = [0xCD81AD,0xECAF80,0xA8CBBA,0xA59BC9,0xE89DBE]
            for i in 0..<8 {
                let a = Float(i)*2.40, h = 0.24+0.19*abs(cos(a))
                let foot = SIMD3<Float>(0.21*cos(a),0,0.21*sin(a))
                let tip = foot+[0.11,h,0.04]
                branch(foot,tip,0.053,0.038,pile[variant%5],planted:true)
                bulb(tip,[0.077,0.11,0.072],pile[(variant+i%2)%5],sides:6,rings:4)
            }
        case .rift: obsidian(variant)
        case .yurt:
            if variant%3 == 0 { sprig(1.45,color:0x669381) }
            else {
                for j in 0..<3 {
                    let a = Float(j)*2.4, h = 0.47+0.2*cos(a)
                    let p = SIMD3<Float>(cos(a)*0.31,0,sin(a)*0.32)
                    branch(p,p+[0,h,0],0.075,0.065,0xCFC4A8,planted:true)
                    let ink: UInt32 = variant%2 == 0 ? 0xA78DD0 : 0xD58B83
                    rings(p+[0,h,0],[0.26,0.24,0.24],[(0.08,-0.10,0xA98CA1),(0.60,-0.10,0xBBAB9B),
                        (1,0,0xF3D5B5),(0.78,0.38,ink),(0.01,0.66,ink)],sides:12,gills:true)
                }
            }
        case .apartment:
            if variant%2 == 0 {
                for i in 0..<9 {
                    let a = Float(i)*2.4, d = SIMD3<Float>(cos(a),0,sin(a))
                    leaf(from:.zero,to:d*(0.34+0.13*cos(a))+[0,0.29+0.1*cos(a),0],width:0.060,tone:0xB89550)
                }
            } else { bulb([0,0.04,0],[0.34,0.16,0.26],0xD5A568,sides:6,rings:3) }
        case .yacht:
            for j in 0..<3 {
                let a = Float(j)*2.40, p = SIMD3<Float>(cos(a)*0.22,0,sin(a)*0.19)
                rings(p,[0.14,0.40+0.23*cos(a),0.16],[(1,0,0x4D414F),(0.86,0.49,0x765964),
                    (0.61,0.83,variant%2 == 0 ? 0xE49B47 : 0x7C7187),(0.01,1,variant%2 == 0 ? 0xF1C76C : 0x9D8B9B)],sides:6,planted:true)
            }
        case .space:
            for i in 0..<7 {
                let a = Float(i)*2.40, d = SIMD3<Float>(cos(a),0,sin(a))
                let p = d*0.24, top = p+d*0.16+[0,0.72+0.23*cos(a),0]
                leaf(from:p,to:top+d*0.12,width:0.051,tone:i%2==0 ? 0x9DA763 : 0x798E58)
                if i%2 == 0 {
                    branch(p,top,0.021,0.014,0x9D9759)
                    bulb(top,[0.058,0.16,0.058],0x8F6546,sides:6,rings:3)
                }
            }
        default:
            if variant == 4 { cap(1,tone:flower) }
            else if variant == 3 { sprig(1,color:leafColor) }
            else { flowers([0xFFF7DC,flower,0x807BE2][variant%3],0.96,form:variant%3) }
        }
    }
}

extension RanchArt {
    func biomeSea(_ habitat: Habitat, tone: UInt32) -> SCNMaterial {
        if habitat == .rift { return dreamOcean() }
        let ink = SCNMaterial()
        ink.lightingModel = .lambert
        ink.diffuse.contents = pigment(tone)
        let body: String
        switch habitat {
        case .forest:
            body = """
                float band = 0.5+0.5*sin(p.y*2.8 + 1.5*sin(p.x*0.38+p.z*0.20));
                _surface.diffuse.rgb *= 0.80+0.24*band;
                """
        case .apartment:
            body = """
                float dune = sin(p.x*0.58+p.z*0.24+2.0*sin(p.y*0.17));
                float slip = smoothstep(-0.08,0.49,dune);
                float ripples = sin(p.x*4.7+p.z*2.3+1.3*sin(p.y*0.7));
                _surface.diffuse.rgb *= 0.76+0.27*slip+0.04*ripples;
                """
        case .yacht:
            body = """
                float t = scn_frame.time*0.14;
                float bend = sin(p.x*0.46 + p.z*0.31 + 1.7*sin(p.y*0.41+t));
                float skin = abs(bend+0.22*sin(p.z*1.9+p.x*1.4-t));
                float hot = 1.0-smoothstep(0.05,0.56,skin);
                _surface.diffuse.rgb = mix(float3(0.39,0.036,0.018),float3(1.0,0.49,0.055),hot);
                _surface.emission.rgb += float3(0.48,0.11,0.011)*(0.41+hot);
                """
        default:
            body = """
                float t = scn_frame.time * \(UIAccessibility.isReduceMotionEnabled ? "0.0" : "0.40");
                float drift = sin(dot(p,float3(0.22,0.19,0.31)) + 0.77*cos(p.z*0.41-p.y*0.23));
                float swell = sin(dot(p,float3(1.33,1.07,1.52)) + 1.36*drift - t);
                float crosswind = cos(dot(p,float3(-0.59,0.74,0.38)) + drift + t*0.46);
                float sheen = smoothstep(0.77,0.99,swell)*smoothstep(0.45,0.95,crosswind);
                _surface.diffuse.rgb *= 0.85+0.13*drift+0.052*swell;
                _surface.diffuse.rgb = mix(_surface.diffuse.rgb,float3(0.49,0.76,0.75),sheen*0.20);
                """
        }
        // The sea's UVs stay planet-fixed as the camera moves.
        ink.shaderModifiers = [.surface:"#pragma body\nfloat2 uv = _surface.diffuseTexcoord * float2(6.2831853,3.1415927);\nfloat3 p = 25.5*float3(sin(uv.y)*cos(uv.x),cos(uv.y),sin(uv.y)*sin(uv.x));\n"+body]
        return ink
    }
}

extension RanchArt {
    /// The cap tops and their braided approaches use the same height function as trail navigation.
    func shelfcapBridge(_ span: TrailCrossing) -> SCNNode {
        var deck = ScenicMesh(), garden = PlanetGarden()
        let bays = span.caps
        let steps = bays*12
        let bandColors: [UInt32] = [0x7779A0,0xD8B4A1,0xAB889E,0x67948F,0x93B7A1,0x67948F,0xAB889E,0xD8B4A1,0x7779A0]
        for i in 0...steps {
            let t = Float(i)/Float(steps)
            let crown = pow(abs(sin(t * .pi * Float(bays))),0.72)
            let width = span.width*0.5 + 0.90*crown
            let rim = span.height(at:t), foot = max(-0.24,rim-1.02-crown*0.34)
            let bands: [(Float,Float)] = [(-0.18,foot),(-0.80,rim-0.49),(-1,rim-0.15),(-0.96,rim),
                (0,rim),(0.96,rim),(1,rim-0.15),(0.80,rim-0.49),(0.18,foot)]
            for (j,band) in bands.enumerated() {
                let up = span.normal(at:t,offset:band.0*width)
                let gill = (j == 1 || j == 7) && !i.isMultiple(of:2)
                let color = gill ? 0x95738B : blendPigments(bandColors[j],0xD2D9AC,0.14*crown)
                let normal = simd_normalize(span.sideAxis*band.0 + up*(j == 0 || j == 8 ? -0.5 : 0.78))
                deck.vertex(up*(PlanetSurface.radius+band.1),normal:normal,u:0,v:0,color:color)
                if i<steps && j+1<bands.count {
                    let k = UInt32(i*bands.count+j), r = UInt32(bands.count)
                    deck.quad(k,k+r,k+1,k+r+1)
                }
            }
            guard i<steps else { continue }
            let next = Float(i+1)/Float(steps)
            for edge: Float in [-1,1] {
                func vine(_ f: Float) -> SIMD3<Float> {
                    let twist = f*Float(bays)*2 * .pi
                    let up = span.normal(at:f,offset:edge*(0.76*span.width+0.18*sin(twist)))
                    return up*(PlanetSurface.radius+span.height(at:f)-0.16+0.15*cos(twist))
                }
                garden.branch(vine(t),vine(next),0.094,0.092,edge<0 ? 0x76976D : 0x597E69)
            }
        }
        for i in 0..<bays {
            let t = (Float(i)+0.5)/Float(bays), p = span.point(at:t)
            garden.move(to:p,height:-0.22)
            garden.scale = 1
            let h = span.height(at:t)+0.10
            garden.branch([0,0,0],[0.06,h,0],0.44,0.27,0xAEAE91)
            garden.rings([0,h-0.45,0],[0.83,0.45,0.77],[(0.29,0,0xA7A48A),(0.66,0.69,0xBAB298),(1,0.88,0xCCB398),(0.02,1,0x9EA78D)],sides:14,gills:true)
            garden.anchor = .zero
            garden.frame = simd_quatf(angle:0,axis:[0,1,0])
        }
        let root = SCNNode()
        let top = deck.geometry()
        let ink = SCNMaterial()
        ink.lightingModel = .lambert
        ink.isDoubleSided = true
        top.firstMaterial = ink
        root.addChildNode(SCNNode(geometry:top))
        let stem = garden.mesh.geometry()
        stem.firstMaterial = material(0xFFFFFF)
        root.addChildNode(SCNNode(geometry:stem))
        return root
    }
}

extension RanchArt {
    func marshPool(_ area: TrailArea) -> SCNNode {
        let root = SCNNode(), center = area.poolCenter, radius = area.poolRadius, water = area.poolWater+0.018
        var pond = ScenicMesh(painted:true), reeds = PlanetGarden()
        for j in 0...6 {
            let r = Float(j)/6
            for k in 0...36 {
                let a = Float(k%36)*2 * .pi/36
                let p = center+radius*TrailPoint(cos(a),sin(a))*(r*area.poolEdge(a))
                let up = PlanetSurface.frame(p).act(SIMD3<Float>(0,1,0))
                pond.vertex(PlanetSurface.point(p,water),normal:up,u:p.x,v:p.y,
                            color:area.habitat == .saltern ? blendPigments(0x91273E,0xD66674,r*r) : blendPigments(0x375F5D,0x657956,r*r))
                if j<6 && k<36 {
                    let b = UInt32(j*37+k)
                    pond.quad(b,b+1,b+37,b+38)
                }
            }
        }
        let waterNode = node(pond.geometry(),0xFFFFFF,on:root)
        let surface = SCNMaterial()
        surface.lightingModel = .lambert
        surface.shaderModifiers = [.surface:"""
            #pragma arguments
            float flow;
            #pragma body
            float2 p = _surface.diffuseTexcoord;
            float t = scn_frame.time*flow;
            float ripple = sin(p.x*3.6+p.y*8.1+1.7*sin(p.x*1.4-t*0.63)-t);
            float flecks = smoothstep(0.82,0.99,ripple)*smoothstep(0.4,0.96,cos(p.x*2.6+p.y*1.3));
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb,float3(0.39,0.59,0.44),flecks*0.19);
            """]
        surface.setValue(NSNumber(value:UIAccessibility.isReduceMotionEnabled ? 0 : 0.58),forKey:"flow")
        waterNode.geometry?.firstMaterial = surface
        waterNode.name = "ground"
        waterNode.castsShadow = false
        if area.habitat == .saltern {
            surface.lightingModel = .blinn
            surface.specular.contents = pigment(0xECD3D9)
            surface.shininess = 0.80
            return root
        }
        for k in 0..<max(1,Int(18*area.sceneryFraction)) {
            let a = Float(k)*2.4, r = 0.39+0.56*abs(sin(a*1.7))
            let p = center+radius*TrailPoint(cos(a),sin(a))*(r*area.poolEdge(a))
            reeds.move(to:p,height:water+0.011,turn:a)
            let size: Float = 0.22+0.15*cos(a)
            reeds.lilyPad([0,0.015,0],radius:size,tone:k%3 == 0 ? 0xA6B059 : 0x719954,bloom:k%6 == 0)
        }
        for k in 0..<max(1,Int(7*area.sceneryFraction)) {
            let a = Float(k)*2.4
            let p = center+radius*TrailPoint(cos(a),sin(a))*(area.poolEdge(a)*1.025)
            reeds.move(to:p,height:area.elevation(at:p),turn:a)
            reeds.undergrowth(.space,variant:k,flower:0xBA8FA9,leafColor:0x799257)
        }
        let plants = reeds.mesh.geometry()
        plants.firstMaterial = material(0xFFFFFF)
        root.addChildNode(SCNNode(geometry:plants))
        return root
    }

    func calderaVent(height: Float) -> SCNNode {
        let node = SCNNode()
        let lava = SCNSphere(radius:1)
        lava.segmentCount = 18
        let molten = SCNNode(geometry:lava)
        molten.simdScale = [0.142*height,0.026*height,0.135*height]
        molten.position.y = height*0.825
        let ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.diffuse.contents = pigment(0xFFC35B)
        ink.emission.contents = pigment(0xF39235)
        ink.emission.intensity = 0.63
        lava.firstMaterial = ink
        molten.castsShadow = false
        node.addChildNode(molten)
        guard !UIAccessibility.isReduceMotionEnabled else { return node }
        let plume = SCNParticleSystem()
        plume.emitterShape = SCNSphere(radius:0.48)
        plume.birthRate = 3
        plume.particleLifeSpan = 2.9
        plume.particleLifeSpanVariation = 0.7
        plume.particleVelocity = 0.85
        plume.particleVelocityVariation = 0.34
        plume.emittingDirection = SCNVector3(0.31,1,-0.13)
        plume.spreadingAngle = 19
        plume.particleSize = 0.6
        plume.particleColor = pigment(0xA9959E,alpha:0.42)
        plume.blendMode = .alpha
        plume.isLightingEnabled = false
        let cloud = UIImage(systemName:"circle.fill")?.withTintColor(.white,renderingMode:.alwaysOriginal)
        plume.particleImage = cloud
        let fade = CAKeyframeAnimation()
        fade.values = [0,0.40,0.22,0]; fade.keyTimes = [0,0.15,0.62,1]
        let grow = CABasicAnimation()
        grow.fromValue = 0.45; grow.toValue = 1.75
        plume.propertyControllers = [.opacity:SCNParticlePropertyController(animation:fade),.size:SCNParticlePropertyController(animation:grow)]
        let vent = SCNNode()
        vent.simdPosition = [0,height*0.91,0]
        vent.addParticleSystem(plume)
        node.addChildNode(vent)
        return node
    }
}
