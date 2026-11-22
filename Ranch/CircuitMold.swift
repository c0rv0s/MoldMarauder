import SceneKit
import UIKit

extension RanchArt {
    static let circuitSurface: SCNMaterial = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 512, height: 160)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ink = renderer.cgContext
            ink.setFillColor(pigment(0x458F7B).cgColor)
            ink.fill(CGRect(origin: .zero, size: size))
            for center: CGFloat in [128, 384] {
                for side: CGFloat in [-1, 1] {
                    ink.saveGState()
                    ink.translateBy(x: center, y: 0)
                    ink.scaleBy(x: side, y: 1)
                    for (i, tip): (Int, CGFloat) in [45, 64, 87].enumerated() {
                        let y = CGFloat(31 + i * 12)
                        ink.setStrokeColor(pigment(0xA5DFB4).cgColor)
                        ink.setLineWidth(3.2)
                        ink.addLines(between: [.init(x: tip + 13, y: 133), .init(x: tip + 13, y: y + 25),
                                               .init(x: tip, y: y + 12), .init(x: tip, y: y)])
                        ink.strokePath()
                        ink.setFillColor(pigment(0xFFD189).cgColor)
                        ink.fillEllipse(in: .init(x: tip - 5.7, y: y - 5.7, width: 11.4, height: 11.4))
                        ink.setFillColor(pigment(0x24584C).cgColor)
                        ink.fillEllipse(in: .init(x: tip - 2.5, y: y - 2.5, width: 5, height: 5))
                    }
                    ink.restoreGState()
                }
            }
        }
        let surface = SCNMaterial()
        surface.lightingModel = .blinn
        surface.diffuse.contents = image
        surface.diffuse.mipFilter = .linear
        return surface
    }()

    func circuitCap(on root: SCNNode) {
        let board = SCNNode()

        let copper: UInt32 = 0xE8AB59, mask: UInt32 = 0x146252
        let edge = roundedMoldPath([
            .init(x: -0.37, y: -0.62), .init(x: 0.37, y: -0.62),
            .init(x: 0.54, y: -0.45), .init(x: 0.81, y: -0.45),
            .init(x: 0.98, y: -0.21), .init(x: 0.92, y: 0.08),
            .init(x: 0.75, y: 0.15), .init(x: 0.72, y: 0.43),
            .init(x: 0.48, y: 0.56), .init(x: 0.27, y: 0.51),
            .init(x: 0.13, y: 0.64), .init(x: -0.20, y: 0.64),
            .init(x: -0.34, y: 0.51), .init(x: -0.57, y: 0.56),
            .init(x: -0.77, y: 0.39), .init(x: -0.75, y: 0.15),
            .init(x: -0.94, y: 0.07), .init(x: -0.99, y: -0.19),
            .init(x: -0.82, y: -0.43), .init(x: -0.56, y: -0.43)
        ], rounding: 0.23)
        for (color, depth, z): (UInt32, CGFloat, Float) in [
            (0x174D49, 0.065, -0.055), (copper, 0.025, -0.010), (mask, 0.06, 0.0325)
        ] {
            node(SCNShape(path: edge, extrusionDepth: depth), color, at: .init(0, 0, z), on: board)
        }

        let tracks = CGMutablePath()
        let pads = UIBezierPath()
        let drills = UIBezierPath()
        for side: CGFloat in [-1, 1] {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: side * x, y: y) }
            func via(_ x: CGFloat, _ y: CGFloat) {
                let center = point(x, y)
                for (path, radius): (UIBezierPath, CGFloat) in [(pads, 0.063), (drills, 0.029)] {
                    path.append(UIBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                           width: 2 * radius, height: 2 * radius)))
                }
            }
            for (pinY, bend, endX, endY): (CGFloat, CGFloat, CGFloat, CGFloat) in [
                (-0.12, 0.40, 0.74, -0.28), (0.04, 0.51, 0.83, -0.10), (0.20, 0.41, 0.62, 0.34)
            ] {
                tracks.addLines(between: [point(0.25, pinY), point(bend, pinY),
                                          point(bend + abs(endY - pinY), endY), point(endX, endY)])
                via(endX, endY)
                box(board, copper, Float(side) * 0.246, Float(pinY), 0.099, 0.125, 0.067, 0.061, bevel: 0.012)
            }
            for (x, reach): (CGFloat, CGFloat) in [(0.07, 0.095), (0.16, 0.28)] {
                tracks.addLines(between: [point(x, -0.16), point(x, -0.31),
                                          point(reach, -0.31 - (reach - x)), point(reach, -0.54)])
                box(board, copper, Float(side * reach), -0.55, 0.073, 0.09, 0.13, 0.02, bevel: 0.009)
            }
        }
        tracks.addLines(between: [.init(x: 0.15, y: 0.24), .init(x: 0.15, y: 0.32),
                                  .init(x: 0.25, y: 0.42), .init(x: 0.39, y: 0.42), .init(x: 0.47, y: 0.34)])
        let foil = tracks.copy(strokingWithWidth: 0.038, lineCap: .butt, lineJoin: .round, miterLimit: 2)
        node(SCNShape(path: UIBezierPath(cgPath: foil), extrusionDepth: 0.006), 0xA1E6AA,
             at: .init(0, 0, 0.067), on: board)
        node(SCNShape(path: pads, extrusionDepth: 0.008), copper, at: .init(0, 0, 0.075), on: board)
        node(SCNShape(path: drills, extrusionDepth: 0.003), 0x183F3B, at: .init(0, 0, 0.082), on: board)

        box(board, 0x23303C, 0, 0.04, 0.144, 0.45, 0.47, 0.15, bevel: 0.034)
        oval(board, 0xB7C8BD, -0.135, 0.183, 0.220, 0.026, 0.026, 0.009)
        box(board, 0xD9E3CE, 0, 0.04, 0.22, 0.15, 0.022, 0.009, bevel: 0.004)

        // The red through-hole LED echoes the original sprite.
        for x: Float in [0.47, 0.62] {
            box(board, copper, x, 0.34, 0.156, 0.036, 0.038, 0.18, bevel: 0.008)
        }
        oval(board, 0x831F34, 0.545, 0.34, 0.242, 0.135, 0.135, 0.042)
        oval(board, 0xF04442, 0.545, 0.34, 0.310, 0.108, 0.108, 0.133, gloss: true, glow: true)
        let cap = board.flattenedClone()
        cap.position = .init(0, 1.235, 0.15)
        cap.eulerAngles.x = -1.06
        root.addChildNode(cap)
    }
}
