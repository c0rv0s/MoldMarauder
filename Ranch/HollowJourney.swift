import Observation
import SceneKit
import SwiftUI
import simd

struct HollowJourneyView: View {
    let game: RanchGame
    let leave: () -> Void
    @State private var controls = HollowControls()
    @State private var confirmingReplay = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .topLeading) {
            HollowSurface(look: game.keeperLook, checkpoint: game.riftJourney.checkpoint,
                          kingFreed: game.kingIsFree, active: scenePhase == .active, controls: controls,
                          reached: game.reachHollowCheckpoint, released: { _ = game.freeMoldKing() }, leave: leave)
                .id(game.keeperLook.outfit)
                .ignoresSafeArea()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Playable planet surface"))
                .accessibilityAction(named: Text("Walk forward")) { controls.world?.stepForward() }
                .accessibilityAction(named: Text("Approach the King’s prison")) { controls.world?.approachPrison() }
                .accessibilityAction(named: Text("Zoom out")) { controls.world?.adjustZoom(by: 0.8) }
                .accessibilityAction(named: Text("Zoom in")) { controls.world?.adjustZoom(by: 1.25) }
                .accessibilityHidden(controls.cinematic || game.kingIsFree)

            if !game.kingIsFree && !controls.cinematic {
                VStack {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("The Hollow").font(RanchTheme.title(25)).accessibilityAddTraits(.isHeader)
                            Text(controls.atPrison ? String(localized: "The King’s prison") : String(localized: "Crystal Shell"))
                                .font(RanchTheme.body(12, weight: .bold))
                        }
                        Spacer()
                    }
                    Spacer()
                    HStack {
                        Button(action: leave) {
                            RanchIcon.brokenFold.view(size: 28).frame(width: 48, height: 48)
                                .background(RanchTheme.base.opacity(0.80), in: .circle)
                                .overlay { Circle().strokeBorder(RanchTheme.line) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Return to the Rift"))
                        Spacer()
                        if controls.atPrison {
                            Button("Call the nine Guardians") { controls.world?.approachPrison() }
                                .buttonStyle(RanchActionStyle(color: RanchTheme.mint))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }

            if game.kingIsFree {
                RiftModal(alignment: .bottom, dim: 0.21) {
                    Text("The Mold King is free").font(RanchTheme.title(27)).accessibilityAddTraits(.isHeader)
                    Text("“You crossed ten worlds, again and again, until all nine Guardians could find their way to me. Thank you, Keeper.”")
                    Text("Replay the adventure in Challenge Mode with stronger worms and molds that are harder to catch.")
                    Button("Replay in Challenge Mode") { confirmingReplay = true }
                        .buttonStyle(RanchActionStyle(color: RanchTheme.mint))
                    Button("Return to the Rift", action: leave).buttonStyle(RanchActionStyle(color: RanchTheme.muted))
                }
            }
        }
        .background(RanchTheme.base)
        .foregroundStyle(RanchTheme.cream)
        .confirmationDialog("Begin Challenge Mode?", isPresented: $confirmingReplay, titleVisibility: .visible) {
            Button("Start Challenge Mode", role: .destructive) { _ = game.startChallenge() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Start at Gloamwell Wood with new ranches and nine sealed prisons. Your diamonds, phase crystals, and offline harvest tier carry over.")
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            game.resume()
            while !Task.isCancelled {
                game.tick(encountersActive: false)
                do { try await Task.sleep(for: .milliseconds(500)) }
                catch { break }
            }
        }
    }
}

@MainActor @Observable
private final class HollowControls {
    @ObservationIgnored weak var world: HollowWorldView?
    var atPrison = false
    var cinematic = false
}

private struct HollowSurface: UIViewRepresentable {
    let look: KeeperAppearance
    let checkpoint: Int
    let kingFreed: Bool
    let active: Bool
    let controls: HollowControls
    let reached: (Int) -> Void
    let released: () -> Void
    let leave: () -> Void

    func makeUIView(context: Context) -> HollowWorldView {
        HollowWorldView(look: look, checkpoint: checkpoint, kingFreed: kingFreed, controls: controls)
    }

    func updateUIView(_ view: HollowWorldView, context: Context) {
        view.reached = reached
        view.released = released
        view.leave = leave
        view.active = active
    }
}

@MainActor
private final class HollowWorldView: SCNView {
    private let landscape = SCNScene()
    private let cameraRig = SCNNode()
    private let court = SCNNode()
    private let art = RanchArt()
    private let keeper: KeeperModel
    private let prison: CrystalPrison
    private let guardians: [SCNNode]
    private let controls: HollowControls
    private var driver: TrailFrameDriver?
    private var previous: TimeInterval?
    private var gait = KeeperGait()
    private var player: TrailPoint
    private var cameraPoint: TrailPoint
    private var motion = TrailPoint.zero
    private var velocity = TrailPoint.zero
    private var waypoints: [TrailPoint] = []
    private var heading: Float = 0
    private var prisonSelected = false
    private var portalSelected = false
    private var zoom: Float = 1
    private var pinchStart: Float = 1
    private var checkpoint: Int
    private var age: Float = 0
    private var openingAt: Float?
    private var shattered = false
    private var ended: Bool
    private let impact = UIImpactFeedbackGenerator(style: .heavy)
    var reached: ((Int) -> Void)?
    var released: (() -> Void)?
    var leave: (() -> Void)?
    var active = true { didSet { if active != oldValue { updatePlayback() } } }

    init(look: KeeperAppearance, checkpoint: Int, kingFreed: Bool, controls: HollowControls) {
        self.checkpoint = checkpoint
        self.controls = controls
        player = [0, Float(checkpoint) * HollowTerrain.segment]
        cameraPoint = player
        ended = kingFreed
        keeper = art.keeper(look)
        prison = CrystalPrison(.god, height: 12.5, art: art)
        let guardian = art.mold(.metaphase)
        guardians = (0..<RiftJourney.guardianCount).map { _ in guardian.clone() }

        super.init(frame: .zero, options: nil)
        controls.world = self
        scene = landscape
        pointOfView = cameraRig
        preferredFramesPerSecond = 60
        antialiasingMode = .multisampling2X
        isAccessibilityElement = false
        backgroundColor = .black
        let camera = SCNCamera()
        camera.projectionDirection = .vertical
        camera.fieldOfView = 54
        camera.zNear = 0.19
        camera.zFar = 460
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.34
        camera.bloomThreshold = 1.23
        camera.bloomIntensity = 0.25
        cameraRig.camera = camera
        landscape.rootNode.addChildNode(cameraRig)
        art.decorateHollow(landscape.rootNode)
        buildThrone()
        let portal = art.riftPortalModel()
        portal.name = "hollow-return"
        place(portal, at: HollowTerrain.returnPortal, lift: 0, yaw: 0)
        landscape.rootNode.addChildNode(portal)

        landscape.rootNode.addChildNode(keeper.root)
        keeper.root.simdScale = .init(repeating: KeeperGait.modelScale)
        keeper.net.grip.isHidden = true
        keeper.zapper.isHidden = true
        if kingFreed {
            prison.shell.isHidden = true
            prison.captive.position.y = 0.04
            setFreedGuardians()
        }
        moveKeeper(dt: 0)
        updateCamera()

        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(dragged(_:)))
        pan.maximumNumberOfTouches = 1
        tap.require(toFail: pan)
        addGestureRecognizer(tap)
        addGestureRecognizer(pan)
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(zoomed(_:))))
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let window { contentScaleFactor = min(2, window.screen.scale) }
        updatePlayback()
    }

    private func updatePlayback() {
        let playing = active && window != nil
        if playing && driver == nil {
            let driver = TrailFrameDriver { [weak self] time in self?.frame(time) }
            self.driver = driver
            delegate = driver
            isPlaying = true
            rendersContinuously = true
        } else if !playing {
            driver = nil
            delegate = nil
            previous = nil
            velocity = .zero
            motion = .zero
            isPlaying = false
            rendersContinuously = false
        }
    }

    private var reduced: Bool { UIAccessibility.isReduceMotionEnabled }
    private var movable: Bool { active && !ended && openingAt == nil }

    private func frame(_ time: TimeInterval) {
        let dt = min(0.08, max(0, Float(time - (previous ?? time))))
        previous = time
        age += dt
        if let openingAt, !ended { animateRelease(age - openingAt) }
        else if !ended { moveKeeper(dt: dt) }

        let target = player
        cameraPoint += (target - cameraPoint) * min(1, dt * 9)
        updateCamera()
    }

    private func moveKeeper(dt: Float) {
        let previous = player
        let force = min(1, simd_length(motion))
        var wanted = force > 0.05 ? motion * ((KeeperGait.jogSpeed + (KeeperGait.runSpeed - KeeperGait.jogSpeed) * force) / force) : .zero
        if force <= 0.05 {
            while let next = waypoints.first, simd_distance(next, player) < 0.08 { waypoints.removeFirst() }
            if let next = waypoints.first {
                let delta = next - player
                let distance = simd_length(delta)
                let pace = min(KeeperGait.jogSpeed, sqrt(50 * distance))
                wanted = delta * (pace / distance)
            }
        }
        let delta = wanted - velocity
        velocity += delta * min(1, 30 * dt / max(0.001, simd_length(delta)))
        let step = velocity * dt
        let full = player + step
        if HollowTerrain.canWalk(full) { player = full }
        else {
            let side = player + [step.x, 0]
            let forward = player + [0, step.y]
            if HollowTerrain.canWalk(side) { player = side }
            if HollowTerrain.canWalk(forward) { player = forward }
        }
        let moved = player - previous
        if simd_length_squared(moved) > 0.000001 {
            let turn = atan2(moved.x, moved.y) - heading
            heading += atan2(sin(turn), cos(turn)) * min(1, dt * 14)
        }
        place(keeper.root, at: player, lift: 0.025, yaw: heading)
        gait.advance(distance: simd_length(moved), dt: dt)
        keeper.pose(gait, feet: [gait.foot(0), gait.foot(1)], reducedMotion: reduced)

        let next = min(RiftJourney.finalCheckpoint, max(0, Int(player.y / HollowTerrain.segment)))
        if next > checkpoint {
            for passed in (checkpoint + 1)...next { reached?(passed) }
            checkpoint = next
        }
        let near = player.y >= HollowTerrain.finish && simd_distance(player, HollowTerrain.prison) <= 6.9
        if near != controls.atPrison { controls.atPrison = near }
        if near && prisonSelected { callGuardians() }
        if portalSelected && simd_distance(player, HollowTerrain.returnPortal) <= 2.1 {
            portalSelected = false
            leave?()
        }
    }

    private func place(_ node: SCNNode, at p: TrailPoint, lift: Float, yaw: Float) {
        node.simdPosition = HollowTerrain.point(p, lift: lift)
        node.simdOrientation = HollowTerrain.frame(p) * simd_quatf(angle: yaw, axis: [0, 1, 0])
    }

    private func updateCamera() {
        let frame = HollowTerrain.frame(cameraPoint)
        let ground = HollowTerrain.point(cameraPoint)
        let view = min(zoom, 2.25)
        let normal = frame.act([0, 1, 0])
        let orbit = max(0, min(1, (zoom - 2.25) / 2.95))
        var position = ground + frame.act([0, 12.2 * view, -16.4 * view])
        var focus = ground + frame.act([0, 0.9, 2.5])
        position += (ground + frame.act([0, 61, -57]) - position) * orbit
        focus += (ground + frame.act([0, -10, 22]) - focus) * orbit
        var up = normal
        if let began = openingAt, !reduced {
            let t = min(1, (age - began) / 2.15)
            let blend = t * t * (3 - 2 * t)
            let seat = court.simdConvertPosition([0, 8.6, -20], to: nil)
            let subject = court.simdConvertPosition([0, shattered ? 1.65 : 5.4, 0], to: nil)
            position += (seat - position) * blend
            focus += (subject - focus) * blend
            up = simd_normalize(normal + (court.simdOrientation.act([0, 1, 0]) - normal) * blend)
        }
        cameraRig.simdPosition = position
        cameraRig.simdLook(at: focus, up: up, localFront: [0, 0, -1])
    }

    func approachPrison() {
        guard movable else { return }
        if controls.atPrison { callGuardians() }
        else {
            walk(to: HollowTerrain.approach)
            prisonSelected = !waypoints.isEmpty
        }
    }

    func stepForward() {
        guard movable else { return }
        walk(to: player + [0, 3.0])
    }

    func adjustZoom(by factor: Float) {
        guard movable else { return }
        zoom = min(5.2, max(0.61, zoom / factor))
    }

    private func walk(to target: TrailPoint) {
        motion = .zero
        velocity = .zero
        prisonSelected = false
        portalSelected = false
        waypoints = HollowTerrain.canWalk(target) ? TrailNavigation.leg(from: player, to: target, open: HollowTerrain.canWalk) : []
    }

    @objc private func dragged(_ gesture: UIPanGestureRecognizer) {
        guard movable else { return }
        if gesture.state == .began || gesture.state == .changed {
            waypoints.removeAll()
            prisonSelected = false
            portalSelected = false
            let input = gesture.translation(in: self)
            let vector = TrailPoint(-Float(input.x), -Float(input.y))
            motion = vector / max(62, simd_length(vector))
        } else {
            motion = .zero
        }
    }

    @objc private func zoomed(_ gesture: UIPinchGestureRecognizer) {
        guard movable else { return }
        if gesture.state == .began { pinchStart = zoom; motion = .zero }
        else if gesture.state == .changed || gesture.state == .ended {
            zoom = min(5.2, max(0.61, pinchStart / Float(gesture.scale)))
        }
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard movable else { return }
        let hits = hitTest(gesture.location(in: self), options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .ignoreHiddenNodes: true])
        for hit in hits {
            var node: SCNNode? = hit.node
            while let current = node {
                switch current.name {
                case "king-prison":
                    approachPrison()
                    return
                case "hollow-return":
                    walk(to: HollowTerrain.returnPortal + [0, 1.5])
                    portalSelected = !waypoints.isEmpty
                    return
                case "hollow-shell":
                    let target = HollowTerrain.chart(SIMD3(hit.worldCoordinates))
                    guard HollowTerrain.canWalk(target) else { return }
                    walk(to: target)
                    let mark = art.trailTapMark(.steps, reduced: reduced)
                    place(mark, at: target, lift: 0.06, yaw: heading)
                    landscape.rootNode.addChildNode(mark)
                    return
                default: node = current.parent
                }
            }
        }
    }

    private func buildThrone() {
        place(court, at: HollowTerrain.prison, lift: 0.05, yaw: 0)
        landscape.rootNode.addChildNode(court)
        let outer = art.hoop(court, 0xD3ABF5, 6.2, 0.048, 0, 0.10, 0, glow: true)
        outer.castsShadow = false
        prison.root.name = "king-prison"
        prison.root.eulerAngles.y = .pi
        prison.captive.simdScale = .init(repeating: 2.2)
        prison.captive.position.y = 2.4
        prison.shell.addChildNode(art.hollowPrisonCrown(radius: 4.4, height: 12.5))
        court.addChildNode(prison.root)
        for i in 0..<7 {
            let a = Float(i) * .pi / 6
            let spire = art.hollowCrystalFormation(size: 5.5 + 4 * abs(sin(a * 3)), palette: i % 2 == 0 ? 0 : 1,
                                                   lean: cos(a) * 0.3, seed: UInt64(41 + i))
            spire.position = .init(cos(a) * 10.5, -0.6, sin(a) * 8.5)
            court.addChildNode(spire)
        }
        for guardian in guardians {
            guardian.isHidden = true
            court.addChildNode(guardian)
        }
    }

    private func callGuardians() {
        guard movable, checkpoint == RiftJourney.finalCheckpoint else { return }
        openingAt = age
        controls.cinematic = true
        motion = .zero
        velocity = .zero
        waypoints.removeAll()
        guardians.forEach { $0.isHidden = false }
        impact.prepare()
        RanchSound.shared.play(.lore)
    }

    private func animateRelease(_ elapsed: Float) {
        let blast: Float = reduced ? 1.1 : 4.5
        let target = SIMD3<Float>(0, 5.0, 0)
        if elapsed < blast {
            let swell = min(1, elapsed / blast)
            for (i, guardian) in guardians.enumerated() {
                let a = Float(i) * 2 * .pi / 9 + (reduced ? 0 : elapsed * (0.86 + elapsed * 0.28))
                let radius = reduced ? 6.8 : 10.6 - 4 * swell
                guardian.simdPosition = target + [cos(a) * radius, sin(a * 2 + elapsed) * (reduced ? 0 : 1.9), sin(a) * radius]
                guardian.eulerAngles.y = a + .pi / 2
                guardian.simdScale = .init(repeating: 1.07 + 0.33 * swell)
                guardian.opacity = CGFloat(min(1, elapsed * 1.4))
            }
            prison.glow(swell * swell)
        } else if !shattered {
            shattered = true
            for guardian in guardians {
                let rays = SCNNode()
                court.addChildNode(rays)
                let beam = art.beam(rays, 0xF0B3FF, guardian.simdPosition + [0, 1.2, 0], target, 0.13)
                beam.geometry?.firstMaterial = art.material(0xEEA4FF, glow: true)
                rays.runAction(.sequence([.fadeOut(duration: 0.52), .removeFromParentNode()]))
            }
            prison.shatter(reduced: reduced)
            let settle = SCNAction.move(to: .init(0, 0.04, 0), duration: reduced ? 0.2 : 1.30)
            settle.timingMode = .easeInEaseOut
            prison.captive.runAction(settle)
            impact.impactOccurred(intensity: 1)
            RanchSound.shared.play(.wormBurst)
        }
        if shattered && elapsed > blast + (reduced ? 1.8 : 3.15) {
            ended = true
            setFreedGuardians()
            released?()
        }
    }

    private func setFreedGuardians() {
        for (i, guardian) in guardians.enumerated() {
            let a = Float(i) * .pi * 2 / 9 + 0.2
            let next = SIMD3<Float>(cos(a) * 6.4, 1.8 + 0.38 * sin(a * 3), sin(a) * 4.3)
            guardian.isHidden = false
            guardian.opacity = 1
            guardian.eulerAngles.y = .pi
            guardian.simdScale = .init(repeating: 1.08)
            if reduced {
                guardian.simdPosition = next
            } else {
                guardian.runAction(.move(to: SCNVector3(next), duration: 0.68))
            }
        }
    }

}
