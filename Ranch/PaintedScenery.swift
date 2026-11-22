import SceneKit
import UIKit

extension TrailSite {
    var vistaName: String? {
        switch self {
        case .field(.cave): "GloamwellVista"
        case .field(.forest), .ranch: "PrismwoodVista"
        default: nil
        }
    }
}

extension RanchArt {
    static let pathEdge: UIImage = {
        let rect = CGRect(x: 0, y: 0, width: 192, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            let cg = context.cgContext
            let stops = [0.0,0.04,0.70,1.0,1.0,0.70,0.04,0.0].map { UIColor(white:1,alpha:$0).cgColor } as CFArray
            guard let fade = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:stops,
                                        locations:[0,0.035,0.13,0.23,0.77,0.87,0.965,1]) else { return }
            for row in 0..<256 {
                let t = CGFloat(row) / 256 * 2 * .pi
                let shift = sin(t*3)*3.4 + cos(t*7)*2.1 + sin(t*19)*0.8
                cg.saveGState()
                cg.clip(to: CGRect(x:0,y:row,width:192,height:1))
                cg.drawLinearGradient(fade,start:CGPoint(x:4+shift,y:0),end:CGPoint(x:188+shift,y:0),options:[])
                cg.restoreGState()
            }
        }
    }()

    static let pathPigment: UIImage = {
        let rect = CGRect(x:0,y:0,width:640,height:640)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            let cg = context.cgContext
            pigment(0xBD957D).setFill()
            cg.fill(rect)
            UIImage(named: "TrailSoil")?.draw(in: rect, blendMode: .luminosity, alpha: 0.72)
        }
    }()

    // The trail camera has a fixed bearing, so rooted foliage can share one painted surface.
    func paintedPlant(_ name: String, on root: SCNNode, x: Float, z: Float,
                      height: Float, width: Float, mirror: Bool = false, foliage: UInt32? = nil) {
        let plane = SCNPlane(width: CGFloat(width), height: CGFloat(height))
        let key = name + (foliage.map(String.init) ?? "")
        let ink: SCNMaterial
        if let stored = foliageMaterials[key] {
            ink = stored
        } else {
            ink = SCNMaterial()
            ink.lightingModel = .constant
            ink.diffuse.contents = UIImage(named: name)
            ink.diffuse.mipFilter = .linear
            ink.isDoubleSided = true
            let recolor: String
            switch foliage {
            case 0x56847A:
                recolor = """
                    float leaf = smoothstep(0.025, 0.19, _output.color.r - _output.color.g);
                    float value = dot(_output.color.rgb,float3(0.38,0.49,0.13));
                    _output.color.rgb = mix(_output.color.rgb,value*float3(0.73,1.12,0.93),leaf*0.89);
                    """
            case 0xCA846E:
                recolor = "_output.color.g += max(0.0f,_output.color.r-_output.color.g)*0.32;"
            default: recolor = ""
            }
            ink.shaderModifiers = [.fragment: """
                #pragma transparent
                #pragma body
                if (_output.color.a < 0.16) discard_fragment();
                \(recolor)
                """]
            foliageMaterials[key] = ink
        }
        plane.firstMaterial = ink
        let plant = SCNNode(geometry: plane)
        plant.position = .init(x,height * 0.48,z)
        plant.eulerAngles.y = 0.318
        plant.scale.x = mirror ? -1 : 1
        plant.castsShadow = false
        root.addChildNode(plant)
    }
}
