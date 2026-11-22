import Metal
import SceneKit
import SwiftUI

struct MoldSpecimenScene: UIViewRepresentable {
    let kind: MoldKind
    let yaw: Double
    let pitch: Double
    let aspect: CGFloat
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        let pivot = SCNNode()
        let body = SCNNode()
        let kind: MoldKind
        let motion: MoldMotion?
        private var halfExtent = SIMD3<Float>.zero

        init(kind: MoldKind) {
            self.kind = kind
            let model = RanchArt().mold(kind, flattenStaticParts: false)
            motion = MoldMotion(kind, node: model)
            body.addChildNode(model)
            let mount = SCNNode()
            mount.addChildNode(body)
            pivot.addChildNode(mount)

            // Fit the idle cycle once so bouncing and turning never move the camera.
            pose(at: 0, reduced: true)
            var low = SIMD3<Float>(mount.boundingBox.min)
            var high = SIMD3<Float>(mount.boundingBox.max)
            for frame in 0...48 {
                pose(at: Float(frame) / 8, reduced: false)
                let bounds = mount.boundingBox
                low = simd_min(low, SIMD3<Float>(bounds.min))
                high = simd_max(high, SIMD3<Float>(bounds.max))
            }
            pose(at: 0, reduced: true)
            mount.simdPosition = -(low + high) * 0.5
            halfExtent = (high - low) * 0.5
        }

        func cameraScale(aspect: CGFloat) -> Double {
            // Yaw sweeps X and Z across the screen. Tilt can also project the full height.
            let widthRadius = hypot(halfExtent.x, halfExtent.z)
            return 1.08 * Double(max(simd_length(halfExtent), widthRadius / Float(aspect)))
        }

        func pose(at time: Float, reduced: Bool) {
            let winged = kind.entry.style == .wings
            let flight = winged && !reduced ? MoldMotion.flight(at: time) : 0
            let step = time * 1.15 * kind.disposition.stride
            let (lift, squash) = MoldMotion.bodyPose(kind: kind, winged: winged, time: time, step: step,
                                                      flight: flight, size: 1, darting: false, reduced: reduced)
            body.position.y = lift
            body.simdScale = [1 + squash, 1 - squash, 1 + squash]
            motion?.pose(at: time, step: step, flight: flight, resting: false, reduced: reduced)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(kind: kind) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.isOpaque = false
        view.backgroundColor = .clear
        scene.background.contents = UIColor.clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        let studio = context.coordinator
        scene.rootNode.addChildNode(studio.pivot)

        let camera = SCNNode()
        let lens = SCNCamera()
        lens.usesOrthographicProjection = true
        lens.projectionDirection = .vertical
        lens.orthographicScale = studio.cameraScale(aspect: aspect)
        camera.camera = lens
        camera.position = SCNVector3(0, 0.95, 6)
        camera.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera

        for (type, tint, strength, angle): (SCNLight.LightType, UInt32, CGFloat, SCNVector3) in [
            (.ambient, 0xF9F0E8, 520, .init()),
            (.directional, 0xFFF5EA, 800, .init(-0.52, -0.55, 0)),
            (.directional, 0xD0E8FF, 590, .init(-0.30, 2.48, 0))
        ] {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.color = pigment(tint)
            node.light?.intensity = strength
            node.eulerAngles = angle
            scene.rootNode.addChildNode(node)
        }
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let studio = context.coordinator
        view.pointOfView?.camera?.orthographicScale = studio.cameraScale(aspect: aspect)
        studio.pivot.simdOrientation = simd_quatf(angle: Float(pitch), axis: [1, 0, 0])
            * simd_quatf(angle: Float(yaw), axis: [0, 1, 0])
        if reduceMotion {
            studio.body.removeAction(forKey: "idle")
            studio.pose(at: 0, reduced: true)
        } else if studio.body.action(forKey: "idle") == nil {
            let idle = SCNAction.customAction(duration: 3600) { [weak studio] _, elapsed in
                studio?.pose(at: Float(elapsed), reduced: false)
            }
            studio.body.runAction(.repeatForever(idle), forKey: "idle")
        }
        view.scene?.isPaused = scenePhase != .active
        view.isPlaying = scenePhase == .active && !reduceMotion
        view.setNeedsDisplay()
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.isPlaying = false
        coordinator.body.removeAllActions()
        view.scene = nil
    }
}

struct MoldSilhouette: View {
    let kind: MoldKind
    let size: CGFloat
    @Environment(\.displayScale) private var displayScale
    @State private var silhouette: UIImage?

    var body: some View {
        Group {
            if let silhouette {
                Image(uiImage: silhouette).renderingMode(.template).resizable()
                    .foregroundStyle(RanchTheme.muted.opacity(0.45))
            } else {
                MoldBadge(kind: kind, size: size, locked: true)
            }
        }
        .frame(width: size, height: size)
        .task(id: displayScale) {
            silhouette = Self.render(kind, pixels: ceil(size * displayScale))
        }
    }

    private static func render(_ kind: MoldKind, pixels: CGFloat) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        let mask = SCNMaterial()
        mask.lightingModel = .constant
        mask.diffuse.contents = UIColor.white
        mask.isDoubleSided = true
        let model = RanchArt().mold(kind, flattenStaticParts: false)
        model.enumerateChildNodes { node, _ in
            guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
            geometry.materials = geometry.materials.isEmpty ? [mask] : geometry.materials.map { surface in
                // Keep vertex shaders that shape the mesh, such as the Metaphase's 4D slice.
                guard let shape = surface.shaderModifiers?[.geometry] else { return mask }
                let shaped = surface.copy() as! SCNMaterial
                shaped.lightingModel = .constant
                shaped.shaderModifiers = [.geometry: shape]
                shaped.diffuse.contents = UIColor.white
                shaped.emission.contents = UIColor.black
                shaped.isDoubleSided = true
                return shaped
            }
            node.geometry = geometry
        }

        let mount = SCNNode()
        model.eulerAngles = .init(0.39, -0.15, 0)
        mount.addChildNode(model)
        let (low, high) = mount.boundingBox
        let extent = SIMD3<Float>(high) - SIMD3<Float>(low)
        mount.simdPosition = -(SIMD3<Float>(low) + SIMD3<Float>(high)) * 0.5
        scene.rootNode.addChildNode(mount)

        let camera = SCNNode()
        let lens = SCNCamera()
        lens.usesOrthographicProjection = true
        lens.orthographicScale = 0.59 * Double(max(extent.x, extent.y))
        camera.camera = lens
        camera.position.z = 6
        scene.rootNode.addChildNode(camera)

        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        return renderer.snapshot(atTime: 0, with: CGSize(width: pixels, height: pixels), antialiasingMode: .multisampling4X)
    }
}
