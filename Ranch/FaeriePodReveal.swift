import Accessibility
import SceneKit
import SwiftUI

struct FaeriePodReveal: View {
    let pod: FaeriePod
    let opened: Bool
    let open: () -> Void
    let dismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var titleFocused: Bool

    private var reward: String {
        switch pod.reward {
        case .spores(let count): String(localized: "+\(amount(count)) spores")
        case .diamonds(let count): String(localized: "+\(count) diamonds")
        }
    }

    private var catchMessage: String {
        let spores = String(localized: "Faerie caught! +\(Int(pod.catchSpores)) spores")
        return pod.catchDiamond ? spores + " · " + String(localized: "+1 diamond") : spores
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height*1.35
            let side = wide ? min(proxy.size.width*0.46,proxy.size.height*0.90,440)
                            : min(proxy.size.width,proxy.size.height*0.53,480)
            ZStack {
                LinearGradient(colors:[RanchTheme.base.opacity(0.84),Color(pigment(0x142E34)).opacity(0.92),
                                       RanchTheme.base.opacity(0.97)],startPoint:.top,endPoint:.bottom)
                    .ignoresSafeArea()
                let layout = wide ? AnyLayout(HStackLayout(spacing:14)) : AnyLayout(VStackLayout(spacing:2))
                layout {
                    Color.clear
                        .frame(width:side,height:side)
                        .anchorPreference(key:PodArtBounds.self,value:.bounds) { $0 }
                        .overlay {
                            if !opened {
                                Button(action:open) { Color.clear.contentShape(.rect) }
                                    .buttonStyle(.plain)
                            }
                        }
                        .accessibilityHidden(true)
                    VStack(spacing:9) {
                        Text(opened ? reward : String(localized:"Faerie Pod"))
                            .font(.system(.largeTitle,design:.serif,weight:.bold))
                            .foregroundStyle(opened ? RanchTheme.honey : RanchTheme.cream)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($titleFocused)
                        Text(catchMessage)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(RanchTheme.cream.opacity(0.85))
                        Button(opened ? String(localized:"Back to the trail") : String(localized:"Open pod"),
                               action:opened ? dismiss : open)
                            .buttonStyle(RanchActionStyle(color:RanchTheme.honey))
                            .padding(.top,10)
                            .accessibilityIdentifier("faeriePodAction")
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal,12)
                }
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .backgroundPreferenceValue(PodArtBounds.self) { anchor in
                    GeometryReader { screen in
                        if let anchor {
                            let frame = screen[anchor]
                            PodStage(pod:pod, opened:opened, reduced:reduced, active:scenePhase == .active,
                                     viewport:screen.size, podFrame:frame)
                                .background {
                                    RadialGradient(colors:[RanchTheme.honey.opacity(opened ? 0.22 : 0.12), .clear],
                                                   center:.center,startRadius:1,endRadius:frame.width*0.47)
                                        .frame(width:frame.width,height:frame.height)
                                        .position(x:frame.midX,y:frame.midY)
                                }
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
        }
        .accessibilityAddTraits(.isModal)
        .onAppear { titleFocused = true }
        .onChange(of: opened) { _, revealed in
            if revealed {
                RanchSound.shared.play(.reveal)
                AccessibilityNotification.Announcement(reward).post()
            }
        }
    }
}

private struct PodArtBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct PodStage: UIViewRepresentable {
    let pod: FaeriePod
    let opened: Bool
    let reduced: Bool
    let active: Bool
    let viewport: CGSize
    let podFrame: CGRect

    func makeCoordinator() -> PodTheater { PodTheater() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 30
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.framePod(in:podFrame, viewport:viewport)
        context.coordinator.pose(reward:pod.reward,opened:opened,reduced:reduced)
        view.scene?.isPaused = !active
        view.isPlaying = active && !reduced
    }

    static func dismantleUIView(_ view: SCNView, coordinator: PodTheater) {
        view.isPlaying = false
        view.scene = nil
    }
}

private final class PodTheater {
    let scene = SCNScene()
    let camera = SCNNode()
    private let model = FaeriePodModel()
    private let rewards = SCNNode()
    private let art = RanchArt()
    private var previousPose: (opened: Bool, reduced: Bool)?
    private let cameraOrigin = SIMD3<Float>(0,1.56,7)
    private let podScale = 1.96

    init() {
        scene.background.contents = UIColor.clear
        scene.rootNode.addChildNode(model.root)
        scene.rootNode.addChildNode(rewards)
        let lens = SCNCamera()
        lens.usesOrthographicProjection = true
        lens.orthographicScale = podScale
        lens.projectionDirection = .vertical
        camera.camera = lens
        camera.simdPosition = cameraOrigin
        camera.look(at:.init(0,0.22,0))
        scene.rootNode.addChildNode(camera)
        for (type,color,power,angle): (SCNLight.LightType,UInt32,CGFloat,SCNVector3) in [
            (.ambient,0xF5E5EB,410,.init()),
            (.directional,0xFFF0DA,830,.init(-0.62,-0.65,0)),
            (.directional,0xB1E9E2,580,.init(-0.22,0.86,0)),
            (.directional,0xFBD4A8,680,.init(-0.58,2.90,0))
        ] {
            let lamp = SCNNode()
            lamp.light = SCNLight()
            lamp.light?.type = type
            lamp.light?.color = pigment(color)
            lamp.light?.intensity = power
            lamp.eulerAngles = angle
            scene.rootNode.addChildNode(lamp)
        }
    }

    func framePod(in frame: CGRect, viewport: CGSize) {
        guard frame.height > 0, viewport.height > 0 else { return }
        let unitsPerPoint = Float(2 * podScale / frame.height)
        let right = Float(viewport.width/2 - frame.midX) * unitsPerPoint
        let up = Float(frame.midY - viewport.height/2) * unitsPerPoint
        camera.simdPosition = cameraOrigin + camera.simdWorldRight * right + camera.simdWorldUp * up
        camera.camera?.orthographicScale = podScale * viewport.height / frame.height
    }

    func pose(reward: FaeriePod.Reward, opened: Bool, reduced: Bool) {
        if let previousPose, previousPose.opened == opened && previousPose.reduced == reduced { return }
        let entering = previousPose == nil
        let animateOpening = previousPose?.opened == false && opened && !reduced
        previousPose = (opened,reduced)
        let orientation = model.root.presentation.simdOrientation
        let position = model.root.presentation.simdPosition
        model.root.removeAllActions()
        model.root.simdPosition = .zero
        model.root.eulerAngles = .init(0,-0.08,0)
        if !opened {
            guard !reduced else { return }
            let left = SCNAction.rotateTo(x:0,y:-0.23,z:-0.027,duration:2.4,usesShortestUnitArc:true)
            let right = SCNAction.rotateTo(x:0,y:0.16,z:0.027,duration:2.4,usesShortestUnitArc:true)
            left.timingMode = .easeInEaseOut
            right.timingMode = .easeInEaseOut
            let idle = SCNAction.repeatForever(.sequence([right,left]))
            if entering {
                let sweep: CGFloat = 1.68 * .pi
                model.root.eulerAngles = .init(0,Float(-0.08-sweep),-0.10)
                model.root.position.y = 0.20
                let spin = SCNAction.rotateBy(x:0,y:sweep,z:0.10,duration:0.95)
                spin.timingMode = .easeOut
                let land = SCNAction.move(to:.init(0,0,0),duration:0.95)
                land.timingMode = .easeInEaseOut
                model.root.runAction(.sequence([.group([spin,land]),idle]))
            } else {
                model.root.runAction(idle)
            }
            return
        }

        if animateOpening {
            model.root.simdOrientation = orientation
            model.root.simdPosition = position
            let faceForward = SCNAction.rotateTo(x:0,y:-0.08,z:0,duration:0.28,usesShortestUnitArc:true)
            faceForward.timingMode = .easeOut
            model.root.runAction(.group([faceForward,.move(to:.init(0,0,0),duration:0.28)]))
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animateOpening ? 0.72 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
        for (index,leaf) in model.hinges.enumerated() {
            leaf.eulerAngles.x = index.isMultiple(of:2) ? 0.90 : 0.81
        }
        model.crown.simdPosition = [0.02,1.23,-0.11]
        model.crown.eulerAngles.y = -0.18
        SCNTransaction.commit()
        rewards.childNodes.forEach { $0.removeFromParentNode() }
        if animateOpening { burst(reward) }
    }

    private func burst(_ reward: FaeriePod.Reward) {
        let piece: SCNNode
        let count: Int
        let gravity: Float
        switch reward {
        case .spores:
            let spore = SCNNode()
            art.oval(spore,0xEBAD55,0,0,0,0.84,1,0.78,gloss:true)
            art.oval(spore,0xFFF0A5,-0.27,0.32,0.65,0.25,0.27,0.09,glow:true)
            art.oval(spore,0xAF683A,0.22,-0.29,0.70,0.13,0.14,0.06)
            piece = spore.flattenedClone()
            count = 17
            gravity = 9.8
        case .diamonds(let amount):
            piece = diamond()
            count = amount
            gravity = 13.5
        }
        for i in 0..<count {
            let bit = piece.clone()
            let angle = Float(i)*2.39996
            let variation = Float(i*7%13)/12
            let size: Float = i == 0 ? 0.24 : 0.095 + 0.075*variation
            bit.simdScale = .init(repeating:size)
            bit.eulerAngles = .init(0.12,angle,0.20*sin(angle))
            rewards.addChildNode(bit)
            let origin = SIMD3<Float>(0.13*cos(angle),-0.28,0.18+0.09*sin(angle))
            bit.simdPosition = origin
            bit.opacity = 0
            let spread = 2.4 + 1.15*variation
            let lift = sqrt(2*gravity*(0.95 + 1.34*variation))
            let spin = (i.isMultiple(of:2) ? 1 : -1) * (2.6 + 2.2*variation)
            let flight = SCNAction.customAction(duration:3.0) { node,elapsed in
                let t = Float(elapsed)
                // Air drag limits sideways travel while gravity carries each piece below the screen.
                let drift = (1-exp(-1.65*t))/1.65
                let offset = SIMD3<Float>(cos(angle)*spread*drift, lift*t - 0.5*gravity*t*t,
                                          (0.9+0.8*sin(angle))*drift)
                node.simdPosition = origin+offset
                node.eulerAngles = .init(t*spin,angle+t*3.8,0.20*sin(angle)+t*spin*0.6)
            }
            let delay = 0.22 + 0.018*Double(i%7)
            bit.runAction(.sequence([.wait(duration:delay),.group([.fadeIn(duration:0.045),flight]),
                                     .removeFromParentNode()]))
        }
    }

    private func diamond() -> SCNNode {
        var mesh = ScenicMesh()
        mesh.painted = true
        let tones: [UInt32] = [0x38AEB7,0xA99CE3,0xA9F5ED,0x6277BF,0xF9D9AC,0x76B8D9]
        func ring(_ i: Int, _ r: Float, _ y: Float) -> SIMD3<Float> {
            let a = Float(i)*2 * .pi/8
            return [r*cos(a),y,r*sin(a)]
        }
        func face(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ color: UInt32) {
            let n = simd_normalize(simd_cross(b-a,c-a))
            let start = UInt32(mesh.vertices.count)
            for p in [a,b,c] { mesh.vertex(p,normal:n,u:0,v:0,color:color) }
            mesh.indices += [start,start+1,start+2]
        }
        for i in 0..<8 {
            let a = ring(i,1,0.17), b = ring(i+1,1,0.17)
            let c = ring(i,0.58,0.63), d = ring(i+1,0.58,0.63)
            face([0,-0.91,0],a,b,tones[i%6])
            face(a,c,d,tones[(i+2)%6])
            face(a,d,b,tones[(i+1)%6])
            face(c,[0,0.63,0],d,0xD3FFFF)
        }
        let geometry = mesh.geometry()
        let surface = art.material(0xFFFFFF,gloss:true).copy() as! SCNMaterial
        surface.isDoubleSided = true
        geometry.firstMaterial = surface
        return SCNNode(geometry:geometry)
    }
}
