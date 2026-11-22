import SwiftUI
import SceneKit

@MainActor @Observable private final class HideawayControls {
    weak var room: HideawayView?
    var message: String?
}

struct HideawayScreen: View {
    let home: Habitat
    let game: RanchGame
    let leave: () -> Void
    @State private var controls = HideawayControls()
    @Environment(\.scenePhase) private var phase

    private var moldReady: Bool { (game.finds.nextCatch[home] ?? .distantPast) <= game.now }

    var body: some View {
        ZStack {
            HideawaySurface(game:game,home:home,controls:controls,active:phase == .active,moldReady:moldReady,leave:leave)
                .id(game.keeperLook.outfit)
                .ignoresSafeArea()
                .accessibilityElement(children:.ignore)
                .accessibilityLabel(home.secret.name)
                .accessibilityAction(named:String(localized: "Open the spore cache")) { controls.room?.go(.cache) }
                .accessibilityAction(named:String(localized: "Catch the hidden mold")) { controls.room?.go(.mold) }
                .accessibilityAction(named:String(localized: "Walk to the exit")) { controls.room?.go(.door) }
            VStack(alignment:.leading,spacing:6) {
                HStack(alignment:.top) {
                    Text(home.secret.name).font(RanchTheme.title(26)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    RanchIcon.spores.label(amount(game.state.spores),size:18).font(RanchTheme.body(14,weight:.heavy))
                        .padding(8).background(RanchTheme.base.opacity(0.70),in:.capsule)
                }
                Spacer()
                if let message = controls.message {
                    Text(message).font(RanchTheme.body(15)).padding(12)
                        .background(RanchTheme.panel,in:.rect(cornerRadius:12))
                }
                if phase == .active && game.canShowRabbitTip(.hideaway) {
                    RabbitTipCard(game:game,tip:.hideaway,reply:String(localized: "Let’s look around"))
                }
                Button { leave() } label: { Label(String(localized: "Back to the trail"),systemImage:"arrow.uturn.backward") }
                    .buttonStyle(RanchActionStyle(color:RanchTheme.muted))
            }.padding(.horizontal,16).padding(.vertical,10)
        }
        .foregroundStyle(RanchTheme.cream)
        .onChange(of:moldReady) { _, ready in
            if ready { controls.message = String(localized: "Something stirred in the hideaway.") }
        }
        .accessibilityElement(children:.contain)
        .accessibilityAction(.escape,leave)
    }
}

private struct HideawaySurface: UIViewRepresentable {
    let game: RanchGame
    let home: Habitat
    let controls: HideawayControls
    let active: Bool
    let moldReady: Bool
    let leave: () -> Void

    func makeUIView(context:Context) -> HideawayView {
        let view = HideawayView(game:game,home:home,controls:controls,leave:leave)
        controls.room = view
        return view
    }
    func updateUIView(_ view:HideawayView,context:Context) {
        view.isPlaying = active
        view.scene?.isPaused = !active
        if active && moldReady { view.showMold(returning:true) }
    }
    static func dismantleUIView(_ view:HideawayView,coordinator:()) { view.stop() }
}

@MainActor private final class HideawayView: SCNView {
    typealias Place = HideawayPlace
    let game: RanchGame
    let home: Habitat
    let controls: HideawayControls
    let leave: () -> Void
    private let art = RanchArt()
    private let room = SCNScene()
    private let cameraNode = SCNNode(), keeper = SCNNode()
    private var objects: [Place:SCNNode] = [:]
    private let layout: HideawayLayout
    private var journey: Task<Void,Never>?
    private var walkNumber = 0
    private var packing = false
    private let reduced = UIAccessibility.isReduceMotionEnabled
    private let keeperArt: KeeperModel

    init(game:RanchGame,home:Habitat,controls:HideawayControls,leave:@escaping ()->Void) {
        self.game=game; self.home=home; self.controls=controls; self.leave=leave
        layout = home.hideawayLayout
        keeperArt = art.keeper(game.keeperLook)
        super.init(frame:.zero,options:nil)
        scene = room; antialiasingMode = .multisampling2X; preferredFramesPerSecond = 30
        let s = home.secret
        let backdrop = CAGradientLayer()
        backdrop.colors = [pigment(s.stone).cgColor,pigment(0x211C32).cgColor,pigment(0x201B2C).cgColor]
        backdrop.locations = [0,0.58,1]; backdrop.frame = CGRect(x:0,y:0,width:12,height:400)
        let sky = UIGraphicsImageRenderer(size:backdrop.bounds.size).image { backdrop.render(in:$0.cgContext) }
        room.background.contents = sky
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.usesOrthographicProjection = true
        cameraNode.camera?.projectionDirection = .vertical
        cameraNode.simdPosition = [1.05,9.7,15.2]; cameraNode.look(at:SCNVector3(0,1.15,-0.12))
        room.rootNode.addChildNode(cameraNode); pointOfView=cameraNode
        let ambient = SCNLight(); ambient.type = .ambient; ambient.color = pigment(0xFFEAF2); ambient.intensity=400
        let fill=SCNNode(); fill.light=ambient; room.rootNode.addChildNode(fill)
        let light=SCNLight(); light.type = .directional; light.color=pigment(0xFFF0C9); light.intensity=815
        light.castsShadow = true; light.shadowMode = .forward
        light.shadowMapSize = CGSize(width:1024,height:1024); light.shadowSampleCount = 4
        light.shadowRadius = 2.4; light.shadowColor = pigment(0x342E46,alpha:0.43)
        light.orthographicScale = 7
        let sun=SCNNode(); sun.light=light; sun.simdPosition=[-5,8,4]; sun.look(at:.init()); room.rootNode.addChildNode(sun)
        room.rootNode.addChildNode(art.hideawayTerrain(home,layout:layout))
        art.lightHideaway(home,in:room.rootNode,reducedMotion:reduced)
        install(art.hideawayDoor(home),at:.door)
        install(art.sporeCache(open:game.finds.opened.contains(home)),at:.cache)
        if (game.finds.nextCatch[home] ?? .distantPast) <= game.now { showMold(returning:false) }
        let idle = KeeperGait()
        keeperArt.pose(idle,feet:[idle.foot(0),idle.foot(1)],reducedMotion:reduced)
        keeperArt.root.simdScale = .init(repeating:0.67); keeper.addChildNode(keeperArt.root)
        keeper.simdPosition = layout.landing(for:.door)
        keeper.eulerAngles.y = layout.doorYaw
        room.rootNode.addChildNode(keeper)
        addGestureRecognizer(UITapGestureRecognizer(target:self,action:#selector(tapRoom(_:))))
    }
    func showMold(returning: Bool) {
        guard objects[.mold] == nil, (game.finds.nextCatch[home] ?? .distantPast) <= game.now else { return }
        let s = home.secret
        let mold = art.mold(s.kind); mold.simdScale = .init(repeating:0.87); mold.eulerAngles.y = -0.26
        install(mold,at:.mold)
        if !reduced {
            let motion = MoldMotion(s.kind,node:mold)
            motion?.secretAccents?.startIdle()
            if case .wings(let wings, let bird, _)? = motion {
                let floor = mold.position.y
                let flight = SCNAction.customAction(duration:Double(MoldMotion.flightPeriod)) { node, elapsed in
                    let age = Float(elapsed)
                    let air = MoldMotion.flight(at:age)
                    node.position.y = floor + air*(0.49+0.06*sin(age*5.1))
                }
                mold.runAction(.repeatForever(flight))
                for (index, wing) in wings.enumerated() {
                    let side = wing.side, rest = wing.rest, lag = Float(index%2)*0.34
                    let flap = SCNAction.customAction(duration:Double(MoldMotion.flightPeriod)) { joint, elapsed in
                        let age = Float(elapsed)
                        MoldMotion.poseWing(joint,side:side,rest:rest,bird:bird,at:age,
                                            flight:MoldMotion.flight(at:age),lag:lag,reduced:false)
                    }
                    wing.joint.runAction(.repeatForever(flap))
                }
            } else {
                let bob = SCNAction.moveBy(x:0,y:0.19,z:0,duration:0.56); bob.timingMode = .easeInEaseOut
                mold.runAction(.repeatForever(.sequence([bob,bob.reversed(),.wait(duration:0.16)])))
            }
        }
        if returning && !reduced { mold.opacity = 0; mold.runAction(.fadeIn(duration:0.45)) }
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        let aspect = bounds.width/max(1,bounds.height)
        cameraNode.camera?.orthographicScale = max(4.65,4.98/Double(max(0.25,aspect)))
    }
    func stop() { walkNumber += 1; keeper.removeAllActions(); journey?.cancel(); journey=nil; isPlaying=false; scene?.isPaused=true }
    private func install(_ node:SCNNode,at place:Place) {
        objects[place]?.removeFromParentNode()
        node.name = place.rawValue; node.simdPosition = layout.position(of:place)
        if place == .door { node.eulerAngles.y = layout.doorYaw }
        room.rootNode.addChildNode(node); objects[place]=node
    }
    @objc private func tapRoom(_ rec:UITapGestureRecognizer) {
        let at=rec.location(in:self)
        for hit in hitTest(at,options:[.searchMode:SCNHitTestSearchMode.all.rawValue]) {
            var node:SCNNode?=hit.node
            while let n=node {
                if let name=n.name,let place=Place(rawValue:name) { go(place); return }
                if n.name=="floor" {
                    let p=SIMD3<Float>(hit.worldCoordinates)
                    if abs(p.y-layout.section(at:p.z).height) < 0.08 {
                        walk(to:layout.insideShelf([p.x,p.z]),then:nil)
                    }
                    return
                }
                node=n.parent
            }
        }
    }
    func go(_ place:Place) {
        guard objects[place] != nil else { return }
        walk(to:layout.landing(for:place),then:place)
    }
    private func walk(to end:SIMD3<Float>,then place:Place?) {
        guard !packing else { return }
        walkNumber += 1
        let number = walkNumber
        var start = keeper.presentation.simdPosition
        keeper.removeAllActions()
        keeperArt.root.removeAllActions()
        keeper.simdPosition = start
        var steps: [SCNAction] = [], duration = 0.0
        for point in layout.route(from:start,to:end) {
            let delta = point-start, length = simd_length(delta)
            guard length > 0.001 else { continue }
            let turn = atan2(delta.x,delta.z), time = Double(length)/4.8
            steps.append(.run { node in node.eulerAngles.y = turn })
            steps.append(.move(to:SCNVector3(point),duration:time))
            duration += time
            start = point
        }
        if !reduced && duration > 0.02 {
            var gait = KeeperGait(), previous: CGFloat = 0
            let model = keeperArt
            keeperArt.root.runAction(.customAction(duration:duration) { _,elapsed in
                let dt = Float(max(0,elapsed-previous)); previous = elapsed
                gait.advance(distance:dt*4.8,dt:dt)
                model.pose(gait,feet:[gait.foot(0),gait.foot(1)],reducedMotion:false)
            })
        }
        steps.append(.run { [weak self] _ in
            Task { @MainActor in
                guard let self, self.walkNumber == number else { return }
                let idle = KeeperGait()
                self.keeperArt.pose(idle,feet:[idle.foot(0),idle.foot(1)],reducedMotion:self.reduced)
                if let place { self.arrive(place) }
            }
        })
        keeper.runAction(.sequence(steps))
    }
    private func arrive(_ place:Place) {
        switch place {
        case .door: leave()
        case .cache:
            if game.openSecretCache(home) {
                install(art.sporeCache(open:true),at:.cache)
                controls.message=String(localized: "+\(home.secret.spores.formatted()) spores")
                RanchSound.shared.play(.confirm)
                if !reduced {
                    let center = layout.position(of:.cache)
                    for i in 0..<15 {
                        let a=Float(i)*2.4, p=center+[0,0.65,0]
                        let n=art.oval(room.rootNode,0xFFE697,p.x,p.y,p.z,0.08,0.10,0.08,glow:true)
                        let drift=SCNAction.moveBy(x:CGFloat(cos(a)*0.85),y:CGFloat(0.6+abs(sin(a))),z:CGFloat(sin(a)*0.85),duration:0.55)
                        n.runAction(.sequence([.group([drift,.fadeOut(duration:0.55)]),.removeFromParentNode()]))
                    }
                }
            } else { controls.message=String(localized: "You’ve gathered this cache.") }
        case .mold:
            guard game.catchSecretMold(home),let mold=objects.removeValue(forKey:.mold) else { return }
            packing=true
            mold.removeAllActions()
            mold.enumerateChildNodes { child, _ in child.removeAllActions() }
            keeper.eulerAngles.y = .pi
            let overPack=keeper.simdPosition+[0,1.18,0]
            mold.runAction(.sequence([.move(to:SCNVector3(overPack+[0,0.51,0]),duration:0.21),
                                      .group([.move(to:SCNVector3(overPack),duration:0.18),.scale(to:0.035,duration:0.18)]),.removeFromParentNode()]))
            RanchSound.shared.play(.catchMold)
            controls.message=String(localized: "Caught \(home.secret.kind.entry.name)")
            journey=Task { [weak self] in
                try? await Task.sleep(for:.milliseconds(400))
                self?.packing=false
            }
        }
    }
}
