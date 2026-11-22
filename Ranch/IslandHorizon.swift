import SceneKit
import UIKit

/// Panoramic scenery is measured from the island's landing point. A repeating pair of
/// mirrored panels keeps the horizon continuous on long trips and on wide displays.
struct IslandHorizon {
    let root = SCNNode()
    private let anchor: TrailPoint
    private var planes: [(node:SCNNode, distance:Float, travel:Float, width:Float)] = []

    init(map: TrailMap) {
        anchor = map.start
        let picture = map.site.vistaName.flatMap { UIImage(named:$0) }
        let cave = map.site == .field(.cave)
        let habitat: Habitat
        if case .field(let current) = map.site { habitat = current } else { habitat = .forest }
        let bands = cave ? Self.cave : Self.forest
        for (layer,distance) in [Float(148),86,49].enumerated() {
            let width = distance * 0.99
            let geometry = Self.landscape(layer:layer,width:width,distance:distance,bands:bands,
                                          habitat:habitat,painted:picture != nil)
            let style = SCNMaterial()
            style.lightingModel = .constant
            style.diffuse.contents = picture ?? UIImage.solidWhite
            style.diffuse.mipFilter = .linear
            style.isDoubleSided = true
            style.writesToDepthBuffer = false
            style.readsFromDepthBuffer = false
            geometry.firstMaterial = style
            let n = SCNNode(geometry:geometry)
            n.name = "horizon-\(layer)"
            n.castsShadow = false
            n.eulerAngles.y = 0.318
            n.renderingOrder = -100+layer
            root.addChildNode(n)
            planes.append((n,distance,[0.23,0.62,0.90][layer],width))
        }
    }

    func track(_ focus: SIMD3<Float>) {
        let right = SIMD3<Float>(0.950,0,-0.312), forward = SIMD3<Float>(-0.312,0,-0.950)
        let offset = SIMD3<Float>(focus.x-anchor.x,0,focus.z-anchor.y)
        for layer in planes {
            let shift = (simd_dot(offset,right)*layer.travel).truncatingRemainder(dividingBy:2*layer.width)
            let approach = 12*tanh(simd_dot(offset,forward)/65)*layer.travel
            let height = 6.2 + (focus.y-1.57)*(1-layer.travel*0.54)
            layer.node.simdPosition = [focus.x,height,focus.z] + forward*(layer.distance-16-approach)-right*shift
        }
    }

    // Heights trace the upper edge of the waterfall mesa and the closer treeline,
    // or the inner vault and illuminated ledges in Gloamwell. Coordinates are in the source painting.
    private static let forest: [[Float]] = [
        [160,165,197,202,230,239,246,229,217,191,165,145,145,163,176,119,89,82,90,92,84,77,64],
        [280,267,289,306,325,297,296,318,333,337,356,375,386,369,351,338,324,309,301,281,277,278,270]]
    private static let cave: [[Float]] = [
        [86,83,127,145,131,109,99,69,54,48,53,66,92,108,115,121,112,111,141,151,164,171,154],
        [155,154,166,182,180,186,199,218,246,276,295,310,320,328,346,335,306,279,267,241,239,224,202]]

    private static func landscape(layer: Int,width: Float,distance: Float,bands: [[Float]],
                                  habitat: Habitat,painted: Bool) -> SCNGeometry {
        var mesh = ScenicMesh()
        let columns = 144
        func edge(_ band: Int,_ u: Float) -> Float {
            let samples = bands[band], f = u*Float(samples.count-1), i = min(Int(f),samples.count-2)
            return (samples[i]+(samples[i+1]-samples[i])*(f-Float(i)))/478
        }
        let haze = TrailSite.field(habitat).lighting.horizon
        for tile in -6...6 {
            for j in 0...columns {
                let local = Float(j)/Float(columns)
                let u = tile.isMultiple(of:2) ? local : 1-local
                var top = layer == 0 ? -1.2 : edge(layer-1,u)
                var bottom = layer == 2 ? 1.0 : edge(layer,u)
                if !painted {
                    let a = u*2 * .pi, seed = Float(layer)*2.19 + Float(habitat.level)*0.32
                    var ridge = 0.073*sin(a*2.0+seed)+0.035*cos(a*7+seed)
                    if habitat == .apartment { ridge = 0.061*floor(2*sin(floor(u*28)*9+seed)) }
                    if habitat == .rift || habitat == .space { ridge += 0.048*abs(sin(a*8+seed)) }
                    top = 0.29+0.136*Float(layer)+ridge
                    bottom = 1.2
                }
                let x = (Float(tile)+local-0.5)*width
                let middle = top < 0 ? 0 : top+(bottom-top)*0.56
                let rows = [top,middle,bottom,bottom+0.085,2.4]
                let tex = [top,middle,bottom-0.004,bottom-0.028,bottom-0.045]
                for k in rows.indices {
                    let skyLift: Float = layer == 0 && painted ? 0.21*max(0,1-max(0,rows[k])/max(0.01,bottom)) : 0
                    let y = distance*(0.135-rows[k]*0.55+skyLift)
                    let tone = blendPigments(habitat.palette.cliff,haze,0.83-Float(layer)*0.19+0.035*sin(u*25))
                    mesh.vertex([x,y,0],normal:[0,0,1],u:u,v:min(1,max(0,tex[k])),
                                color:painted ? nil : blendPigments(tone,habitat.palette.fringe,Float(k)*0.045))
                }
                if j > 0 {
                    let start = UInt32(mesh.vertices.count-10)
                    for k in 0..<4 {
                        let a = start+UInt32(k)
                        mesh.quad(a,a+1,a+5,a+6)
                    }
                }
            }
        }
        return mesh.geometry()
    }
}

private extension UIImage {
    static let solidWhite = UIGraphicsImageRenderer(size:CGSize(width:1,height:1)).image { ctx in
        UIColor.white.setFill()
        ctx.fill(CGRect(x:0,y:0,width:1,height:1))
    }
}
