import SceneKit

extension PlanetGarden {
    enum BoughEnd { case start, tip }

    mutating func bough(from start: SIMD3<Float>, through bend: SIMD3<Float>, to end: SIMD3<Float>,
                        base: Float, tip: Float, bark: UInt32, plantedEnd: BoughEnd? = nil) {
        let first = UInt32(mesh.vertices.count)
        let sides = 10, steps = 6
        let bendNormal = simd_cross(bend-start,end-bend)
        let axis = simd_normalize(end-start)
        let right = simd_length_squared(bendNormal)>1e-10 ? simd_normalize(bendNormal)
            : simd_normalize(simd_cross(axis,abs(axis.z)<0.94 ? [0,0,1] : [1,0,0]))
        for j in 0...steps {
            let t = Float(j)/Float(steps), u = 1-t
            let center = start*u*u + bend*(2*u*t) + end*t*t
            let tangent = simd_normalize((bend-start)*u + (end-bend)*t)
            let forward = simd_cross(tangent,right)
            let radius = base*u + tip*t + 0.13*base*pow(u,5)
            for i in 0...sides {
                let a = Float(i%sides)*2 * .pi/Float(sides)
                let normal = right*cos(a)+forward*sin(a)
                let color = blendPigments(bark,0xE2AF78,0.10+0.16*max(0,cos(a-0.7))+0.08*t)
                mesh.vertex(anchor+frame.act((center+normal*radius)*scale),normal:frame.act(normal),u:0,v:0,color:color)
                if j<steps && i<sides {
                    let k = first+UInt32(j*(sides+1)+i)
                    mesh.quad(k,k+1,k+UInt32(sides+1),k+UInt32(sides+2))
                }
            }
        }
        if let plantedEnd {
            let rim = first + (plantedEnd == .start ? 0 : UInt32(steps*(sides+1)))
            recordFooting(from:rim,segments:sides)
        }
    }

    // Each skirt curls underneath. Its scallops shift between layers to expose the shaded hems.
    mutating func leafSkirt(at center: SIMD3<Float>, size: SIMD3<Float>, petals: Int, turn: Float,
                            tone: UInt32, highlight: UInt32, droop: Float = 0.44, shadedTop: Bool = false) {
        let shadow = blendPigments(tone,0x205348,0.56)
        if distantFoliage {
            let shape: [(Float,Float,Float)] = [(0.02,0.02,0),(0.83,0.03,0.82),(1,0.11,1),
                (0.90,0.43,0.71),(0.61,0.76,0.24),(0.30,0.95,0.03),(0.007,1,0)]
            let first = UInt32(mesh.vertices.count), sides = petals*5, stride = UInt32(sides+1)
            for (row,ring) in shape.enumerated() {
                for i in 0...sides {
                    let a = Float(i%sides)*2 * .pi/Float(sides)
                    let lobe = 0.5+0.5*cos((a-turn)*Float(petals))
                    let r = ring.0*(1+0.08*(lobe-0.5)*ring.2)
                    let p = center + size*SIMD3<Float>(r*cos(a),ring.1-droop*lobe*ring.2,r*sin(a))
                    let n = simd_normalize(SIMD3<Float>(cos(a)*ring.0,row < 2 ? -0.6 : ring.1,sin(a)*ring.0)/size)
                    let color = row < 2 ? shadow : blendPigments(tone,highlight,ring.1*0.55)
                    mesh.vertex(anchor+frame.act(p*scale),normal:frame.act(n),u:0,v:0,color:color)
                    if i<sides && row+1<shape.count {
                        let k = first+UInt32(row)*stride+UInt32(i)
                        mesh.quad(k,k+stride,k+1,k+stride+1)
                    }
                }
            }
            return
        }
        rings(center,size,[(0.03,0.04,shadow),(0.77,0.07,shadow),(0.87,0.22,shadow),
              (0.73,0.52,tone),(0.40,0.85,tone),(0.02,0.97,highlight)],sides:24,rough:0.025)
        // Cross sections follow each leaf from its crown to its rounded, downturned tip.
        let sections: [(radius:Float, rise:Float, width:Float)] = [
            (0.025,0.985,0.15),(0.23,0.98,0.88),(0.47,0.86,1.06),(0.68,0.68,1.09),
            (0.84,0.45,1.08),(0.95,0.24,1.04),(1.00,0.09,0.98),(1.018,0.00,0.86),
            (1.017,-0.12,0.68),(1.003,-0.21,0.46),(0.983,-0.265,0.23),(0.969,-0.28,0.022)]
        let sides = 12, stride = sides+1
        let pitch = 2*Float.pi/Float(petals)
        for leaf in 0..<petals {
            let start = mesh.vertices.count
            let bearing = Float(leaf)*pitch+turn
            let blade = blendPigments(tone,highlight,0.08+0.07*sin(bearing*2.3))
            for (j,row) in sections.enumerated() {
                let t = Float(j)/Float(sections.count-1)
                let depth = 0.062*pow(max(0,sin(.pi*t)),0.58)
                let lean = 0.17*(1-t)+0.08*t*sin(bearing*3)
                for k in 0...sides {
                    let b = Float(k%sides)*2 * .pi/Float(sides)
                    let face = cos(b), side = sin(b)
                    let a = bearing+pitch*(lean+side*row.width*0.5)
                    let r = row.radius*(1+0.039*cos(3*bearing+turn)) + depth*face*t
                    let curl = row.rise < 0 ? row.rise*droop/0.44 : row.rise
                    let y = curl+depth*face*(1-t)+0.052*side*side*t+0.050*sin(bearing+turn)*t
                    let v = center + size*SIMD3<Float>(r*cos(a)+0.055*(1-t),y,r*sin(a))
                    let top = blendPigments(blade,highlight,0.43*(1-t)+0.15*max(0,face))
                    let covered = shadedTop ? 0.48*max(0,1-t*1.8) : 0
                    let ink = blendPigments(shadow,top,(0.28+0.72*max(0,face))*(1-covered))
                    mesh.vertex(anchor+frame.act(v*scale),normal:frame.act([0,1,0]),u:0,v:0,color:ink)
                    if j+1<sections.count && k<sides {
                        let q = UInt32(start+j*stride+k)
                        mesh.quad(q,q+1,q+UInt32(stride),q+UInt32(stride+1))
                    }
                }
            }
            for j in sections.indices {
                for k in 0...sides {
                    let q = start+j*stride+k
                    let next = start+j*stride+(k+1)%sides, prev = start+j*stride+(k+sides-1)%sides
                    let around = SIMD3<Float>(mesh.vertices[next])-SIMD3<Float>(mesh.vertices[prev])
                    let hi = start+min(j+1,sections.count-1)*stride+k, lo = start+max(0,j-1)*stride+k
                    let length = SIMD3<Float>(mesh.vertices[hi])-SIMD3<Float>(mesh.vertices[lo])
                    let n = simd_cross(around,length)
                    if simd_length_squared(n)>1e-15 { mesh.normals[q] = SCNVector3(simd_normalize(n)) }
                }
            }
        }
    }

    mutating func woodlandTree(_ type: Int, leaves: UInt32, flower: UInt32, orchard: Bool) {
        let bark: UInt32 = orchard ? 0x957466 : 0x956343
        let fork = SIMD3<Float>(0.026,0.38,0)
        let top = SIMD3<Float>(-0.032,0.77,0.028)
        bough(from:[0,-0.025,0],through:[0.080,0.39,-0.01],to:top,base:0.079,tip:0.028,bark:bark,plantedEnd:.start)
        for k in 0..<3 {
            let a = Float(k)*2.094+0.2
            let d = SIMD3<Float>(cos(a),0,sin(a))
            bough(from:[0.018,0.16,0],through:d*0.077+[0,0.021,0],to:d*0.17-[0,0.01,0],
                  base:0.045,tip:0.010,bark:bark,plantedEnd:.tip)
        }
        let blooming = type == 2
        let canopy = blooming ? blendPigments(flower,leaves,0.16) : leaves
        let light: UInt32 = orchard ? 0xF7D9E0 : blooming ? 0xFFCFAB : 0xCBE07C
        if type == 0 && !orchard {
            for j in 0..<3 {
                let f = Float(j), w = 0.342-f*0.061
                let p = SIMD3<Float>(0.027-0.028*f,0.39+f*0.185,0.012*f)
                let ink = blendPigments(canopy,light,0.09+f*0.14)
                leafSkirt(at:p,size:[w,0.32-f*0.013,w*0.93],petals:7-j,turn:f*2.8,tone:ink,highlight:light,shadedTop:j<2)
            }
            return
        }
        let reach: Float = orchard ? 0.29 : 0.235
        for j in 0..<3 {
            let a = Float(j)*2.31+0.37
            let d = SIMD3<Float>(cos(a),0,sin(a))
            let p = d*reach+[0,0.56+Float(j)*0.075,0]
            bough(from:fork,through:d*0.17+[0,0.41+Float(j)*0.04,0],to:p+[0,0.078,0],
                  base:0.046,tip:0.019,bark:bark)
            let ink = blendPigments(canopy,light,0.10+Float(j)*0.06)
            let w: Float = orchard ? 0.232 : 0.255
            leafSkirt(at:p,size:[w,orchard ? 0.24 : 0.25,w*0.90],petals:6,turn:a,tone:ink,highlight:light,
                      droop:orchard ? 0.69 : 0.42)
            if orchard || blooming {
                for k in 0..<3 {
                    let angle = a+Float(k-1)*0.65
                    let twig = p+[w*0.79*cos(angle),0.024,w*0.79*sin(angle)]
                    let fruit = twig+[0.012,-0.08-0.020*Float(k%2),0.006]
                    branch(twig,fruit,0.005,0.004,bark)
                    bulb(fruit,[0.025,orchard ? 0.036 : 0.024,0.025],orchard ? 0xF8DBBE : 0xF3BE92,sides:8,rings:5)
                }
            }
        }
        leafSkirt(at:top+[0,0.026,0],size:[0.285,0.292,0.25],petals:7,turn:2.6,
                  tone:blendPigments(canopy,light,0.24),highlight:light,droop:orchard ? 0.60 : 0.42)
    }
}
