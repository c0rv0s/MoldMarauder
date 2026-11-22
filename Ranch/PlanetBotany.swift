import SceneKit

extension PlanetGarden {
    /// A folded blade. The lighter ridge picks up light down the center of each leaf.
    mutating func leaf(from a: SIMD3<Float>, to b: SIMD3<Float>, width: Float, tone: UInt32) {
        let axis = b-a
        let side = simd_normalize(SIMD3<Float>(-axis.z,0,axis.x))*width
        let mid = a+axis*0.47
        let ridge = mid+[0,width*0.44,0]
        for sign: Float in [-1,1] {
            let edge = mid + side*sign
            let normal = frame.act(simd_normalize(simd_cross(axis,edge-ridge)*sign * -1))
            let first = UInt32(mesh.vertices.count)
            let points = sign > 0 ? [a,edge,ridge,b] : [a,ridge,edge,b]
            for point in points {
                let ink = point == ridge ? blendPigments(tone,0xFFF09D,0.29) : tone
                mesh.vertex(anchor+frame.act(point*scale),normal:normal,u:0,v:0,color:ink)
            }
            mesh.quad(first,first+1,first+2,first+3)
        }
    }

    mutating func branch(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ bottom: Float, _ top: Float, _ tone: UInt32, planted: Bool = false) {
        let axis = simd_normalize(b-a)
        let across = simd_normalize(simd_cross(axis,abs(axis.z)<0.9 ? [0,0,1] : [1,0,0]))
        let along = simd_cross(axis,across)
        let first = UInt32(mesh.vertices.count)
        for row in 0...1 {
            for i in 0...6 {
                let angle = Float(i%6) * .pi/3
                let n = across*cos(angle)+along*sin(angle)
                let p = row == 0 ? a+n*bottom : b+n*top
                let ink = blendPigments(tone,0xE3AC81,0.07+0.13*max(0,cos(angle)))
                mesh.vertex(anchor+frame.act(p*scale),normal:frame.act(n),u:0,v:0,color:ink)
                if row == 0 && i < 6 {
                    let k = first+UInt32(i)
                    mesh.quad(k,k+1,k+7,k+8)
                }
            }
        }
        if planted { recordFooting(from:first,segments:6) }
    }

    mutating func tussock(_ size: Float, tone: UInt32) {
        for j in 0..<7 {
            let a = Float(j)*2.40
            let d = SIMD3<Float>(cos(a),0,sin(a))
            let base = d*size*0.11
            let top = base+(d*(0.22+0.08*cos(a))+[0,0.22+0.13*sin(a),0])*size
            leaf(from:base,to:top,width:size*0.077,tone:j%3 == 0 ? blendPigments(tone,0xD8CF8F,0.30) : tone)
        }
    }

    mutating func rushes(size: Float, tone: UInt32) {
        tussock(size*1.2,tone:tone)
        for j in 0..<3 {
            let a = Float(j)*2.4
            let d = SIMD3<Float>(cos(a),0,sin(a))
            let base = d*size*0.12
            let tip = base + (d*0.11+[0,0.74+0.18*cos(a),0])*size
            branch(base,tip,size*0.020,size*0.014,tone)
            bulb(tip,[0.052,0.143,0.052]*size,0x977254,sides:6,rings:4)
        }
    }

    mutating func shrub(_ color: UInt32, berries: UInt32, fruiting: Bool) {
        for i in 0..<8 {
            let a = Float(i)*2.40
            let d = SIMD3<Float>(cos(a),0,sin(a)), side = SIMD3<Float>(-d.z,0,d.x)
            let height = 0.39+0.22*cos(a), reach = 0.41+0.13*sin(a)
            let ink = blendPigments(color,0xB8CE80,0.09+0.16*cos(a)*cos(a))
            let first = UInt32(mesh.vertices.count)
            let rows = 8, sides = 10
            for j in 0...rows {
                let t = Float(j)/Float(rows)
                let center = d*(0.04+reach*t) + [0,height*sin(t*1.81),0]
                let axis = simd_normalize(d*reach+[0,height*1.81*cos(t*1.81),0])
                let face = simd_normalize(simd_cross(side,axis))
                let width = max(0.004,pow(max(0,sin(t * .pi)),0.61))*(0.09+0.10*t)
                for k in 0...sides {
                    let b = Float(k%sides)*2 * .pi/Float(sides)
                    let p = center+side*(width*cos(b))+face*(width*0.30*sin(b))
                    let normal = simd_normalize(side*(0.30*cos(b))+face*sin(b)-axis*(0.21*cos(t * .pi)))
                    let tone = blendPigments(ink,0xE1DD9C,t*(0.14+0.09*sin(b)))
                    mesh.vertex(anchor+frame.act(p*scale),normal:frame.act(normal),u:0,v:0,color:tone)
                    if j<rows && k<sides {
                        let q = first+UInt32(j*(sides+1)+k)
                        mesh.quad(q,q+UInt32(sides+1),q+1,q+UInt32(sides+2))
                    }
                }
            }
            if fruiting && i%3 == 0 {
                let fruit = d*0.21+[0,height*0.99,0]
                branch(d*0.06,fruit,0.023,0.012,color)
                for j in 0..<3 {
                    let p = fruit+side*(Float(j-1)*0.066)+[0,j == 1 ? 0.057 : 0,0]
                    bulb(p,[0.063,0.065,0.062],berries,sides:8,rings:4)
                }
            }
        }
    }

    mutating func sprig(_ s: Float, color: UInt32) {
        for i in 0..<5 {
            let a = Float(i)*2.40, d = SIMD3<Float>(cos(a),0,sin(a))
            let side = SIMD3<Float>(-d.z,0,d.x)
            let length = s*(0.46+0.12*cos(a))
            for j in 0..<4 {
                let t = Float(j)*0.24
                let p = (d*t+[0,0.11+0.70*t-0.40*t*t,0])*length
                let next = p + (d+[0,0.5-t,0])*length*0.32
                leaf(from:p,to:next,width:s*0.034,tone:color)
                for sign: Float in [-1,1] {
                    let tip = next+side*(sign*(0.33-0.23*t)*length)
                    leaf(from:p,to:tip,width:s*(0.044-0.021*t),tone:blendPigments(color,0xD4DB7E,t*0.6))
                }
            }
        }
    }

    mutating func flowers(_ tone: UInt32, _ size: Float, form: Int = 0) {
        let oldScale = scale
        scale *= size
        defer { scale = oldScale }
        let leafTone: UInt32 = 0x6EAD56
        for i in 0..<3 {
            let a = Float(i)*2.4, d = SIMD3<Float>(cos(a),0,sin(a))
            let p = d*Float(i)*0.18
            let h: Float = (form == 2 ? 0.67 : 0.40)+0.12*cos(a)
            let top = p+[0,h,0]+d*0.10
            branch(p,top,0.025,0.012,leafTone)
            leaf(from:p+[0,0.09,0],to:p+d*0.29+[0,0.23,0],width:0.082,tone:leafTone)
            leaf(from:p+[0,0.16,0],to:p-d*0.23+[0,0.30,0],width:0.071,tone:0x83BD61)
            if form == 2 {
                for j in 0..<5 {
                    let t = Float(j)*2.40
                    let stalk = top+[0,Float(j-4)*0.105,0]
                    let nod = SIMD3<Float>(cos(t),0,sin(t))
                    let pedicel = stalk+nod*0.103+[0,0.033,0]
                    branch(stalk,pedicel,0.014,0.009,leafTone)
                    let bell = pedicel+nod*0.030
                    rings(bell,[0.105,0.19,0.105],[(0.15,-0.48,0x7974A9),(0.70,-0.78,0x716AA4),
                          (1,-0.85,0xCEBEE3),(0.73,-0.54,tone),(0.61,-0.20,tone),
                          (0.28,0.0,0xB6A6D3),(0.01,0.025,leafTone)],sides:7,rough:0.12)
                }
            } else {
                let count = form == 0 ? 8 : 5
                for k in 0..<count {
                    let angle = Float(k)*2 * .pi/Float(count)
                    let edge = SIMD3<Float>(cos(angle),form == 0 ? 0.13 : 0.52,sin(angle))
                    leaf(from:top,to:top+edge*0.22,width:form == 0 ? 0.059 : 0.099,tone:tone)
                }
                bulb(top+[0,0.037,0],[0.073,0.051,0.073],0xFFCA53,sides:7,rings:3)
            }
        }
    }
}
