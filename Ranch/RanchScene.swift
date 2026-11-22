import Observation
import SceneKit
import SwiftUI
import os
import simd

struct TrailGateOffer: Identifiable {
    let site: TrailSite
    let area: Int
    let name: String
    let cost: Int
    var id: String { "\(site.key).\(area)" }
}

enum RiftOffer: Equatable {
    case prison(Int), portal
}

enum SentryInteraction: Equatable {
    case inspect(UUID)
    case place(packed: UUID?)
}

@MainActor @Observable
final class TrailControls {
    @ObservationIgnored weak var world: TrailWorldView?
    var area: String?
    var zoomPercent = 100
    var inFlight = false
    var showingCatch = false
    var fallingPod: UUID?
    var fainting = false
    var blackout = false
    var sentryInteraction: SentryInteraction?
    var placementIssue: String?
    var atSecretDoor = false
    var hideaway: Habitat?
    var gateOffer: TrailGateOffer?
    var riftOffer: RiftOffer?
    var riftCinematic = false
    @ObservationIgnored var spawnAtRift = false
    var playerPosition: TrailPoint? { world?.islandPosition }

    func adjustZoom(by factor: Float) { world?.adjustZoom(by: factor) }
    var note: TrailMarker?
    var noteReward = false
    var careRow: String?
    var nurseryRecipe: MoldKind?
    func walkToTrough() { world?.visitTrough() }
    func walkToNursery() { world?.visitNursery() }

    func interact() { world?.interact() }
    func walkHome() { world?.walkHome() }
    func walkToShip() { world?.walkToShip() }
    func followPip() { world?.followPip() }
    func enterHideaway() { world?.enterHideaway() }
    func fly(to habitat: Habitat) -> Bool { world?.launch(to:habitat) ?? false }
    func deploy() { world?.deploy() }
    func confirmPlacement() { world?.confirmPlacement() }
    func pickUpSentry() { world?.pickUpSentry() }
    func closeSentry() { world?.closeSentry() }
    func fireDeathRay() { world?.fireDeathRay() }
    func engageWorm() { world?.engageWorm() }
    func stepForward() { world?.stepForward() }
}

struct RanchSurface: UIViewRepresentable {
    let game: RanchGame
    let controls: TrailControls
    let site: TrailSite
    let active: Bool
    let starfall: Bool
    let onOpenPanel: (RanchPanel) -> Void

    func makeUIView(context: Context) -> TrailWorldView {
        TrailWorldView(game: game, controls: controls, onOpenPanel: onOpenPanel)
    }

    func updateUIView(_ view: TrailWorldView, context: Context) {
        view.onOpenPanel = onOpenPanel
        view.showStarfall = starfall
        view.isActive = active
        view.accessibilityElementsHidden = !active
        view.isHidden = controls.hideaway != nil
    }
}

final class TrailFrameDriver: NSObject, SCNSceneRendererDelegate {
    private let pending = OSAllocatedUnfairLock<TimeInterval?>(initialState:nil)
    private let advance: @MainActor @Sendable (TimeInterval) -> Void

    init(advance: @escaping @MainActor @Sendable (TimeInterval) -> Void) {
        self.advance = advance
    }

    func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        // Prepare the next pose after SceneKit consumes this one. Coalesce ticks if the UI is busy.
        let schedule = pending.withLock { latest in
            let idle = latest == nil
            latest = time
            return idle
        }
        guard schedule else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let latest = pending.withLock { value in
                defer { value = nil }
                return value
            }
            if let latest { advance(latest) }
        }
    }
}

@MainActor
final class TrailWorldView: SCNView, UIGestureRecognizerDelegate {
    private enum Creature {
        case resident(RanchMold)
        case wild(WildNest)

        var kind: MoldKind {
            switch self {
            case .resident(let mold): mold.kind
            case .wild(let nest): nest.kind
            }
        }

        var name: String {
            switch self {
            case .resident(let mold): mold.id.uuidString
            case .wild(let nest): nest.id
            }
        }
    }

    private final class Actor {
        let creature: Creature
        let node: SCNNode
        let shadow: SCNNode
        let motion: MoldMotion?
        let motionOffset: Float
        let winged: Bool
        let hidingPlace: HidingPlace?
        let home: TrailPoint
        var position: TrailPoint
        var direction: Float
        var phase: Float
        var flight: Float = 0
        var nextTurn: Float = 0
        var boop: Float = 0
        var revealed: Bool
        var revealHop: RevealHop?
        var bondLookUntil: Float = 0
        var nudgeTarget: TrailPoint?
        var restUntil: Float = 0
        var returning = false
        var dodges = 0
        var dartUntil: Float = 0
        var escapeUntil: Float = 0
        var impactAt: Float = -10
        var impactNormal = TrailPoint.zero
        var yaw: Float = 0.27
        var fenceHop: FenceHop?
        var contact: MoldContact?
        var hatchStart: Float?

        init(creature: Creature, node: SCNNode, shadow: SCNNode, hidingPlace: HidingPlace?, home: TrailPoint) {
            self.creature = creature
            self.node = node
            self.shadow = shadow
            self.hidingPlace = hidingPlace
            self.home = home
            motion = MoldMotion(creature.kind,node:node)
            motionOffset = .random(in:0..<MoldMotion.flightPeriod)
            winged = creature.kind.entry.style == .wings
            position = home
            direction = .random(in: -3.1...3.1)
            phase = .random(in: 0...1)
            revealed = hidingPlace == nil
        }

        func size(at date: Date) -> Float {
            if case .resident(let mold) = creature, mold.juvenile(at:date) { return 0.46 }
            return 0.70
        }

        func settleMotion(at time: Float, reduced: Bool) {
            flight = 0
            motion?.pose(at:time+motionOffset,step:phase,flight:0,resting:true,reduced:reduced)
        }
    }

    private enum HidingPlace {
        case canopy(SCNNode, motion: SCNNode, rest: simd_quatf)
        case burrow(SCNNode)

        var tapPoint: SCNVector3? {
            switch self {
            case .canopy(let plant,let motion,_):
                guard plant.presentation.opacity > 0.25 else { return nil }
                let (low,high) = motion.geometry?.boundingBox ?? motion.boundingBox
                let middle = SCNVector3((SIMD3<Float>(low)+SIMD3<Float>(high))*0.5)
                return motion.presentation.convertPosition(middle,to:nil)
            case .burrow(let mound):
                return mound.position
            }
        }

        func rustle(at time: Float, nearby: Bool, reduced: Bool) {
            switch self {
            case .canopy(let plant,let motion,let rest):
                let beat = time.truncatingRemainder(dividingBy:2.4)
                let sway = sin(beat*29)*max(0,1-beat/0.48)*(reduced ? 0.025 : nearby ? 0.17 : 0.12)
                motion.simdOrientation = rest*simd_quatf(angle:sway,axis:[0,0,1])
                if plant !== motion { motion.simdPosition = [sway*0.72,abs(sway)*0.15,0] }
            case .burrow(let mound):
                let tremble = sin(time*7)*(reduced ? 0.035 : 0.11)
                mound.simdScale = [1-tremble*0.4,1+tremble,1-tremble*0.4]
            }
        }

        func discard() {
            switch self {
            case .canopy(let plant,let motion,let rest):
                motion.removeAction(forKey:"nest-reveal")
                motion.simdOrientation = rest
                if plant !== motion { motion.simdPosition = .zero }
            case .burrow(let mound):
                mound.removeFromParentNode()
            }
        }
    }

    private struct RevealHop {
        let began: Float
        let from: TrailPoint
        let underground: Bool
    }

    private struct FenceHop {
        var approach: ArraySlice<TrailPoint>
        let takeoff: TrailPoint
        let landing: TrailPoint
        var airborneAt: Float?
    }

    private struct MoldContact {
        let began: Float
        let toward: TrailPoint
        let fight: Bool
        let defeated: Bool
        let showsImpact: Bool
        var beats = 0
    }

    private struct Swallow {
        let prey: SCNNode
        let resident: Bool
        let origin: SIMD3<Float>
        let scale: SIMD3<Float>
        let start: Float
        let full: Bool
        var bit = false
        var gulped = false
    }

    private final class Enemy {
        static let riseDuration: Float = 0.92
        static let biteWindup: Float = 0.42
        let burrow: TrailPoint
        var landing: TrailPoint
        var landed = false
        var targetableAt: Float { risesAt - Self.riseDuration * 0.84 }
        let model: WormModel
        let pips: [SCNNode]
        let risesAt: Float
        var position: TrailPoint
        var worm: RiftWorm
        var angle: Float = 0
        var hit: Float = 0
        var stride: Float = 0
        var strikeAt: Float?
        var chewsUntil: Float = 0
        var meal: Swallow?
        var node: SCNNode { model.root }

        init(model: WormModel, worm: RiftWorm, pips: [SCNNode], position: TrailPoint, risesAt: Float) {
            self.model = model
            self.worm = worm
            self.pips = pips
            self.position = position
            self.burrow = position
            self.landing = position
            self.risesAt = risesAt
        }
    }

    private struct PackDrop {
        let begins: Float
        let index: Int
        var origin: SIMD3<Float>?
    }

    private var drops: [String:PackDrop] = [:]
    private var deliveries: [UUID] = []
    private var arrivalsInView: Set<UUID> = []
    private var lastDrop: Float = 0
    private var flapAngle: Float = 0
    private var boardAfterUnpacking = false

    private struct Defense {
        let pylon: TrailPylon
        let model: SentryModel
        var nextShot: Float
    }

    private struct ZapperAction {
        let target: UUID
        let startedAt: Float
        var fired = false
    }

    private enum Target: Equatable {
        case mold(String), worm(UUID), sentry(UUID), gate(Int), note(String), care(RanchBuilding), riftPortal, crystalPrison(Int), guardian(Int), nursery, faerie, ship, hideaway, crowdedGate

        init?(nodeName: String) {
            if nodeName == "hideaway" { self = .hideaway; return }
            if nodeName == "crowdedGate" { self = .crowdedGate; return }
            if nodeName == "ship" { self = .ship; return }
            if nodeName == "rift-portal" { self = .riftPortal; return }
            if nodeName == "nursery" || nodeName == "pairingLamp" { self = .nursery; return }
            if nodeName == "faerie" { self = .faerie; return }
            let tag = nodeName.split(separator: ":", maxSplits: 1)
            guard tag.count == 2 else { return nil }
            switch tag[0] {
            case "crystal-prison":
                guard let index = Int(tag[1]) else { return nil }
                self = .crystalPrison(index)
            case "guardian":
                guard let index = Int(tag[1]) else { return nil }
                self = .guardian(index)
            case "mold": self = .mold(String(tag[1]))
            case "care":
                guard let building = RanchBuilding(rawValue:String(tag[1])) else { return nil }; self = .care(building)
            case "note": self = .note(String(tag[1]))
            case "sentry":
                guard let id = UUID(uuidString:String(tag[1])) else { return nil }
                self = .sentry(id)
            case "worm":
                guard let id = UUID(uuidString: String(tag[1])) else { return nil }
                self = .worm(id)
            case "gate":
                guard let id = Int(tag[1]) else { return nil }
                self = .gate(id)
            default: return nil
            }
        }
    }

    private let game: RanchGame
    private let controls: TrailControls
    private let trailScene = SCNScene()
    private let art = RanchArt()
    private let cameraRig = SCNNode()
    private let sun = SCNNode()
    private let skyFill = SCNNode()
    private var itinerary = FlightItinerary()
    private var flight: PlanetFlight?
    private var starLanding: StarMoldLanding?
    private var dockedShip: SCNNode?
    private var closeZoom: Float = TrailWorldView.defaultZoom
    private var zoomGoal: Float?
    private var rabbitMarker: SCNNode?
    private var arrivalHold: Float = 0
    private var constructionFocus: SIMD3<Float>?
    private var buildingReveal: SCNNode?
    private var constructionPan: Float = 0
    private var keeperYaw: Float = 0.15
    private var faeriePoint = TrailPoint.zero
    private let sky = PlanetSky()
    private let ambient = SCNNode()
    private var weather: PlanetWeather?
    private var sunlight = SIMD3<Float>(-0.4,0.8,0.3)
    private var nextWeather: Float = 0
    private var nextDaylight: Float = 0
    private var motes: SCNNode?
    private let inhabitants = SCNNode()
    private let feedback = UIImpactFeedbackGenerator(style: .soft)
    private static let defaultZoom: Float = 1.64
    private var zoom: Float = TrailWorldView.defaultZoom
    private var pinchStart: Float = TrailWorldView.defaultZoom
    private weak var pinchHost: UIWindow?
    private lazy var zoomGesture: TrailPinchGesture = {
        let gesture = TrailPinchGesture(target:self,action:#selector(changeZoom(_:)))
        gesture.delegate = self
        return gesture
    }()
    private let orbitZoom: Float = 6
    private var compassDown: TrailPoint { map.site == .field(.rift) ? [0, 1] : [0.312, 0.950] }
    private var compassRight: TrailPoint { [compassDown.y, -compassDown.x] }
    private var map: TrailMap
    private var hideawayEntrance: HideawayEntrance?
    private var scenery: TrailScenery?
    private var openAreas: Set<Int> = [0]
    private var cameraState: (target: SIMD3<Float>, zoom: Float, pan: Float)?
    private var canopies: [(node: SCNNode, center: SIMD3<Float>, radius: Float)] = []
    private var coverSettled = false
    private var stoneCells: [SIMD2<Int32>:[TrailObstacle]] = [:]
    private var solidsByCell: [SIMD2<Int32>:[TrailObstacle]] = [:]
    private var hopTime: Float = 1
    private var takeoffHeight: Float?
    private var lastStone: TrailPoint?
    private weak var keeperShadow: SCNNode?
    private var priorGates: Set<String>?
    private var sanctuary: RiftSanctuary?
    private var observedRun: UUID?
    private var riftRelease: (index: Int, time: Float, step: Int, camera: SIMD3<Float>)?
    private let crystalHaptics = UIImpactFeedbackGenerator(style: .rigid)
    private var previousPalette: PlanetDaylight.Palette?
    private var farmLevels: [RanchBuilding:Int] = [:]
    private var cloverBed: SCNNode?
    private var feedPile: SCNNode?
    private var farmModels: [RanchBuilding:SCNNode] = [:]
    private var buildingLots: [RanchBuilding:RanchLot] = [:]
    private var actors: [String: Actor] = [:]
    private var gateCount: (herd:Int, capacity:Int)?
    private var crowdSign: SCNNode?
    private var hungryVisitor: Actor?
    private var feedingStop = TrailPoint.zero
    private var feedingPath: [TrailPoint] = []
    private var nextNudge: Float = 0
    private var entranceStirred = false
    private var grazingCount = 0
    private var grazingElapsed: Float = 0
    private var observedStray: UUID?
    private var enemies: [UUID: Enemy] = [:]
    private var wormPreyKinds: Set<MoldKind> = []
    private var defenses: [UUID: Defense] = [:]
    private var preview: SCNNode?
    private var footprint: SCNNode?
    private var placementPoint: TrailPoint?
    private weak var touchedFaerie: SCNNode?
    private var faerieArrival: Float = 0
    private var faerieCenter = TrailPoint.zero
    private var faerie: SCNNode?
    private var templates: [MoldKind: SCNNode] = [:]
    private var keeper: KeeperModel?
    private var keeperAppearance: KeeperAppearance?
    private var hurtGeometry: [(node: SCNNode, normal: SCNGeometry, red: SCNGeometry)] = []
    private var hurtUntil: Float?
    private var faintedAt: Float?
    private var wokeAtRanch = false
    private var player: TrailPoint
    private var focus: SIMD3<Float> = .zero
    private var facing: Float = 0.18
    private var gait = KeeperGait()
    private var velocity = TrailPoint.zero
    private var pinching = false
    private var motion: TrailPoint = .zero
    private var waypoints: [TrailPoint] = []
    private var clickTarget: Target?
    private var phase: Float = 0
    private var lastFrame: CFTimeInterval?
    private var frameDriver: TrailFrameDriver?
    private var nextContext: Float = 0
    private var foliageElapsed: Float = 0
    private var nextSync: Float = 0
    private var nextPursuit: Float = 0
    private var nextBump: Float = 0
    private var nextZap: Float = 0
    private final class CatchAction {
        let actor: Actor
        let nest: WildNest
        let start: Float
        let origin: SIMD3<Float>
        var captured = false
        var pickup = SIMD3<Float>.zero
        init(_ actor: Actor,_ nest: WildNest,_ start: Float) {
            self.actor = actor; self.nest = nest; self.start = start
            origin = actor.node.simdPosition
        }
    }
    private var catchAction: CatchAction?
    private var zapperAction: ZapperAction?
    private var fenceLevel = -1
    private var fence: SCNNode?
    var islandPosition: TrailPoint { player }
    var onOpenPanel: (RanchPanel) -> Void
    var isActive = true {
        didSet {
            if oldValue != isActive { updatePlayback() }
        }
    }
    var showStarfall = false {
        didSet { if oldValue != showStarfall { updatePlayback() } }
    }

    init(game: RanchGame, controls: TrailControls, onOpenPanel: @escaping (RanchPanel) -> Void) {
        self.game = game
        self.controls = controls
        self.onOpenPanel = onOpenPanel
        let map = TrailMap.make(game.site)
        self.map = map
        player = map.start
        super.init(frame: .zero, options: nil)
        let savedZoom = Float(UserDefaults.standard.double(forKey: "ranch.planetZoom"))
        if savedZoom > 0 { closeZoom = min(2.3,max(0.59,savedZoom)) }
        if game.learningRanch || UIAccessibility.isReduceMotionEnabled {
            zoom = closeZoom
        } else {
            zoom = orbitZoom
            arrivalHold = 1.4
        }
        controls.world = self
        scene = trailScene
        preferredFramesPerSecond = 60
        antialiasingMode = .multisampling2X
        backgroundColor = UIColor.black
        let camera = SCNCamera()
        camera.projectionDirection = .vertical
        camera.fieldOfView = 52
        camera.zNear = 0.26
        camera.zFar = 600
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.24
        camera.saturation = 1.02
        camera.contrast = 0.055
        camera.bloomThreshold = 1.14
        camera.bloomIntensity = 0.17
        camera.bloomBlurRadius = 8.3
        cameraRig.camera = camera
        trailScene.rootNode.addChildNode(cameraRig)
        trailScene.rootNode.addChildNode(inhabitants)
        pointOfView = cameraRig
        lighting()
        cameraRig.addChildNode(sky.node)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(dragToMove(_:)))
        pan.maximumNumberOfTouches = 1
        tap.delegate = self
        tap.require(toFail: pan)
        isMultipleTouchEnabled = true
        tap.require(toFail: zoomGesture)
        addGestureRecognizer(tap)
        addGestureRecognizer(pan)
        isAccessibilityElement = false
        sync()
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let window {
            let scale = min(2,window.screen.scale)
            if contentScaleFactor != scale { contentScaleFactor = scale }
        }
        if pinchHost !== window {
            pinchHost?.removeGestureRecognizer(zoomGesture)
            window?.addGestureRecognizer(zoomGesture)
            pinchHost = window
        }
        updatePlayback()
    }

    private func updatePlayback() {
        let play = window != nil && (isActive || showStarfall || riftRelease != nil)
        if play && frameDriver == nil {
            let driver = TrailFrameDriver { [weak self] time in self?.frame(at:time) }
            frameDriver = driver
            delegate = driver
            rendersContinuously = true
            isPlaying = true
        } else if !play {
            lastFrame = nil
            delegate = nil
            frameDriver = nil
            motion = .zero
            velocity = .zero
            isPlaying = false
            rendersContinuously = false
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let aspect = Double(bounds.width / bounds.height)
        cameraRig.camera?.fieldOfView = min(58,max(45,56-(aspect-0.43)*13))
        sky.resize(bounds,fov:cameraRig.camera?.fieldOfView ?? 55)
        cameraState = nil
        if flight == nil, starLanding == nil { setCamera(at: focus) }
    }

    private func lighting() {
        func lamp(_ node: SCNNode, type: SCNLight.LightType, color: UInt32, strength: CGFloat, euler: SCNVector3) {
            let light = SCNLight()
            light.type = type
            light.color = pigment(color)
            light.intensity = strength
            node.light = light
            node.eulerAngles = euler
            trailScene.rootNode.addChildNode(node)
        }
        lamp(ambient,type:.ambient,color:0xCEE2ED,strength:360,euler:.init())
        lamp(sun,type:.directional,color:0xFFE6BF,strength:1_075,euler:.init(-0.94,-0.55,0))
        sun.light?.castsShadow = true
        sun.light?.shadowColor = pigment(0x393B75,alpha:0.48)
        sun.light?.shadowRadius = 3.5
        sun.light?.shadowSampleCount = 4
        sun.light?.shadowMapSize = .init(width: 1024, height: 1024)
        sun.light?.orthographicScale = 19
        lamp(skyFill,type:.directional,color:0xA8C3FF,strength:310,euler:.init(-0.29,2.95,0))
    }

    private func setCamera(at target: SIMD3<Float>) {
        if let state = cameraState, state.zoom == zoom, state.pan == constructionPan, simd_distance_squared(state.target,target) < 0.00000025 { return }
        cameraState = (target,zoom,constructionPan)
        coverSettled = false
        let p = TrailPoint(target.x,target.z)
        let frame = PlanetSurface.frame(p)
        let wide = min(1,max(0,(zoom-1.1)/(orbitZoom-1.1)))
        let blend = wide*wide*(3-2*wide)
        let surface = PlanetSurface.point(p,target.y)
        let isRift = map.site == .field(.rift)
        let rearEdge = isRift ? min(1, max(0, (map.riftPortal.y - p.y - 1.75) / 3.6)) : 0
        let overlook = rearEdge * rearEdge * (3 - 2 * rearEdge)
        let aim = surface*(1-blend*(1-constructionPan)) + frame.act([0, -4.0, -8.5]) * overlook * (1 - blend)
        let ratio = max(0.25,min(1,Float(bounds.width/max(1,bounds.height))))
        let fov = Float(cameraRig.camera?.fieldOfView ?? 55) * .pi/360
        let fit = (PlanetSurface.radius+3.4)/sin(atan(tan(fov)*ratio))*1.055
        let swell = isRift ? max(0, min(1, (map.riftPortal.y + 14 - p.y) / 10)) : 0
        let offset: SIMD3<Float> = switch map.site {
        case .field(.rift): [0, 5.45 + 2.05 * swell + 6.5 * overlook, 9.30 + 6.8 * swell - 9 * overlook]
        case .field(.yurt): [2.6, 7.85, 7.25]
        default: [2.75, 5.95, 8.39]
        }
        let near = surface + frame.act(offset*min(2.5,zoom))
        let orbitX: Float = isRift ? 0 : 0.14
        let far = frame.act(simd_normalize(SIMD3<Float>(orbitX,1,-0.27))*fit)
        cameraRig.simdPosition = simd_mix(near,far,SIMD3(repeating:blend))
        let up = simd_cross(cameraRig.simdPosition-aim,frame.act([compassRight.x, 0, compassRight.y]))
        cameraRig.simdLook(at:aim,up:simd_normalize(up),localFront:[0,0,-1])
        aimLights(at:simd_mix(surface,.zero,SIMD3(repeating:blend)))
        sun.light?.orthographicScale = CGFloat(14+22*blend)
        motes?.simdPosition = surface
        motes?.isHidden = blend > 0.15
    }

    private func aimLights(at center: SIMD3<Float>) {
        sun.simdPosition = center + sunlight*35
        sun.simdLook(at:center,up:[0,0,1],localFront:[0,0,-1])
        let fill = simd_normalize(-sunlight + SIMD3<Float>(0.32,0.27,-0.18))
        skyFill.simdPosition = center+fill*35
        skyFill.simdLook(at:center,up:[0,0,1],localFront:[0,0,-1])
    }

    private func updateAtmosphere(force: Bool = false) {
        guard force || phase >= nextWeather else { return }
        nextWeather = phase + 1.0/15
        let time = PlanetDaylight.elapsed
        let up = PlanetSurface.frame(player).act(SIMD3<Float>(0,1,0))
        if force || phase >= nextDaylight {
            nextDaylight = phase+0.25
            let light = PlanetDaylight(time:time,at:up,habitat:game.state.habitat)
            sunlight = light.sun
            if force || light.palette != previousPalette {
                previousPalette = light.palette
                sky.apply(light.palette,habitat:game.state.habitat)
                sun.light?.color = pigment(light.palette.key)
                ambient.light?.color = pigment(light.palette.ambient)
                ambient.light?.intensity = CGFloat(light.palette.ambientPower)
                skyFill.light?.color = pigment(light.palette.fill)
                skyFill.light?.intensity = CGFloat(light.palette.fillPower)
            }
            let wide = min(1,max(0,(zoom-1.1)/(orbitZoom-1.1)))
            let target = PlanetSurface.point([focus.x,focus.z],focus.y)
            aimLights(at:target*(1-wide*wide*(3-2*wide)))
        }
        weather?.update(time:time,camera:cameraRig.simdPosition,keeper:keeper?.root.simdPosition ?? up*PlanetSurface.radius,
                        zoom:zoom,reduced:UIAccessibility.isReduceMotionEnabled)
    }

    func sync() {
        guard flight == nil else { return }
        let site = game.site
        if scenery == nil || map.site != site {
            let old = map.site != site && observedRun == game.riftJourney.runID ? scenery?.root : nil
            let departure = dockedShip?.simdPosition
            load(site)
            if let old, let departure, let ship = dockedShip, let scenery, !UIAccessibility.isReduceMotionEnabled {
                trailScene.rootNode.addChildNode(old)
                flight = PlanetFlight(previous:old,destination:scenery.root,ship:ship,departure:departure,
                                      arrival:ship.simdPosition,surfaceFrame:ship.simdOrientation,encounter:itinerary.next(),art:art)
                inhabitants.isHidden = true
                motes?.isHidden = true
                sky.node.isHidden = true
                trailScene.background.contents = flight?.sky
                _ = flight?.advance(0,camera:cameraRig)
                Task { @MainActor [weak self] in self?.controls.inFlight = self?.flight != nil }
                return
            }
        }

        if let portal = scenery?.root.childNode(withName: "rift-portal", recursively: false) {
            art.chargeRiftPortal(portal, ready: game.riftJourney.passage != .seeking)
        }
        if let dockedShip {
            art.setShipReady(dockedShip, ready: game.readyDestination != nil, reducedMotion: UIAccessibility.isReduceMotionEnabled)
        }
        let farm = game.farm
        let expandedFence = fenceLevel >= 0 && game.pastureLevel > fenceLevel
        var newTrough = false
        for building in RanchBuilding.allCases {
            let level = farm.level(building)
            guard level != farmLevels[building] else { continue }
            let upgraded = farmLevels[building].map { level > $0 } ?? false
            let previous = farmModels[building]
            farmLevels[building] = level
            let lot = building.lot(at: level)
            buildingLots[building] = lot
            let model = art.farmStructure(building, level:level, habitat:game.state.habitat)
            model.name = "care:"+building.rawValue
            place(model,at:lot.center)
            scenery?.root.addChildNode(model)
            farmModels[building] = model
            if building == .plot { cloverBed = model.childNode(withName:"clover",recursively:true) }
            if building == .trough {
                feedPile = model.childNode(withName:"feed",recursively:true)
                newTrough = true
            }
            if upgraded { frameConstruction(of:model) }
            if upgraded, let previous, !UIAccessibility.isReduceMotionEnabled {
                art.construct(model,replacing:previous,habitat:game.state.habitat,size:lot.size)
            } else {
                previous?.removeFromParentNode()
            }
        }
        if let cloverBed {
            art.growClover(in:cloverBed,progress:farm.cloverGrowth(at:game.now),reduced:UIAccessibility.isReduceMotionEnabled)
        }
        if let feedPile {
            art.setFeed(in:feedPile,filled:farm.fedUntil > game.now,animate:!newTrough && !UIAccessibility.isReduceMotionEnabled)
        }
        if fenceLevel != game.pastureLevel {
            let assemble = expandedFence && !UIAccessibility.isReduceMotionEnabled
            let next = art.planetFence(map, level: game.pastureLevel, assembling: assemble)
            if assemble, let fence {
                art.retireFence(fence, into: next, from: fenceLevel, to: game.pastureLevel)
            } else {
                fence?.removeFromParentNode()
            }
            scenery?.root.addChildNode(next)
            fence = next
            fenceLevel = game.pastureLevel
        }
        if expandedFence { play(.construction, at:frontGate) }
        if expandedFence, buildingReveal == nil, !game.learningRanch,
           !UIAccessibility.isReduceMotionEnabled, !pinching, zoom < 2.3,
           game.activeWorms.isEmpty, game.wormWarningSeconds == nil {
            let center = TrailMap.ranchCenter
            constructionFocus = [center.x, ground(center)+1.25, center.y]
            zoomGoal = nil
            arrivalHold = 3.6
        }
        if map.inPasture(player,level:fenceLevel,inset:-1), overlapsBuilding(player,clearance:0.30) { clearBuildSite() }
        if keeperAppearance != game.keeperLook { clearCatch(); equipKeeper() }

        let gates = game.expedition.gates
        if gates != priorGates {
            openAreas = Set(map.areas.lazy.map(\.id).filter { self.map.access(to:$0,gates:gates) })
            for (area, gate) in scenery?.gates ?? [:] {
                let open = gates.contains(map.gateID(area))
                if open && !gate.isHidden && priorGates != nil {
                    let up = gate.simdOrientation.act([0,2,0])
                    gate.runAction(.sequence([.move(by:SCNVector3(up),duration:0.46),.hide()]),forKey:"open")
                } else {
                    gate.isHidden = open
                }
            }
            priorGates = gates
        }
        for marker in map.markers {
            guard let sign = scenery?.root.childNode(withName:"note:\(marker.id)",recursively:false) else { continue }
            sign.isHidden = !game.canReadTrailNotes
            if game.expedition.notes.contains(marker.id), sign.childNode(withName:"read",recursively:false) == nil {
                let check = art.fieldSign("✓",color:0xBBF9C5)
                check.name = "read"; check.position.y = sign.boundingBox.max.y + 0.16
                check.simdScale = .init(repeating:0.68)
                sign.addChildNode(check)
            }
        }

        var wild = map.wildlife.filter { game.isAvailable($0) && map.access(to:$0.area,gates:gates) }
        let stray = game.strayNest
        if let stray { wild.append(stray) }
        let escaped = game.farm.stray
        let newEscape = stray != nil && escaped != observedStray
        let escapeOrigin = escaped.flatMap { actors[$0.uuidString]?.position }
        observedStray = escaped
        let hatches = game.takeHatches()
        if !arrivalsInView.isEmpty && drops.isEmpty && simd_distance_squared(player,TrailMap.ranchCenter)>256 {
            arrivalsInView.removeAll()
        }
        arrivalsInView.formUnion(deliveries)
        arrivalsInView.formUnion(hatches.keys)
        var interacting: Set<UUID> = []
        var departing = enemies.values.filter { $0.meal?.resident == true && $0.meal?.gulped == false }.count
        for (key, actor) in actors {
            guard case .resident(let mold) = actor.creature else { continue }
            if actor.contact?.defeated == true { departing += 1 }
            else if actor.contact != nil || actor.hatchStart != nil || drops[key] != nil
                        || clickTarget == .mold(key) || phase < actor.dartUntil {
                interacting.insert(mold.id)
            }
        }
        let grazing = PastureDisplay.residents(from:game.residents,level:fenceLevel,arrivals:arrivalsInView,
                                              interacting:interacting,departing:departing)
        grazingCount = grazing.count
        if !arrivalsInView.isEmpty {
            arrivalsInView.formIntersection(grazing.map(\.id))
        }
        scheduleDrops()
        let live = grazing.map(Creature.resident) + wild.map(Creature.wild)
        let ids = Set(live.map(\.name))
        for id in drops.keys where !ids.contains(id) { drops.removeValue(forKey:id) }
        for (id, actor) in actors {
            guard actor.contact?.defeated != true else { continue }
            if ids.contains(id) {
                guard case .resident = actor.creature, actor.contact == nil, actor.hatchStart == nil, drops[id] == nil,
                      overlapsBuilding(actor.home, clearance: 0.30) || overlapsBuilding(actor.position, clearance: 0.28)
                else { continue }
            }
            actors.removeValue(forKey: id)
            actor.node.removeFromParentNode()
            actor.shadow.removeFromParentNode()
            actor.hidingPlace?.discard()
        }
        for creature in live where actors[creature.name] == nil {
            // Prepare upcoming drops one sync ahead, spreading model creation across the delivery.
            if let drop = drops[creature.name], drop.begins > nextSync + 0.08 { continue }
            if case .resident(let mold) = creature, let parents = hatches[mold.id] {
                let pair = parents.compactMap { actors[$0.uuidString]?.position }
                let near = pair.count == 2 && simd_distance(pair[0],pair[1]) < 2.5
                    ? (pair[0]+pair[1])/2 : pair.first
                insert(creature,hatchNear:near)
                if let baby = actors[creature.name] {
                    baby.hatchStart = phase
                    baby.node.simdScale = .init(repeating:0.12)
                    burst(at:position(of:baby.position,lift:0.48),color:0xFFD2B1,power:0.65)
                }
            } else {
                insert(creature)
            }
        }
        if newEscape, let stray, let runaway = actors[stray.id] { beginFenceHop(runaway,from:escapeOrigin) }
        finishBoardingIfReady()
        syncFarmFeedback()

        let incoming = game.activeWorms
        wormPreyKinds = incoming.isEmpty ? [] : game.wormPreyKinds
        let active = Set(incoming.map(\.id))
        for id in enemies.keys.filter({ !active.contains($0) && enemies[$0]?.meal == nil }) {
            removeEnemy(id, burrowing: true)
        }
        for worm in incoming {
            if let enemy = enemies[worm.id] {
                enemy.worm = worm
                let filled = CGFloat(worm.health) * CGFloat(enemy.pips.count) / CGFloat(worm.maxHealth)
                for (index,pip) in enemy.pips.enumerated() { pip.opacity = 0.19 + 0.81 * max(0, min(1, filled - CGFloat(index))) }
            } else { insert(worm) }
        }

        let built = game.pylons(at: site)
        let installed = Set(built.map(\.id))
        for id in defenses.keys where !installed.contains(id) {
            defenses.removeValue(forKey:id)?.model.root.removeFromParentNode()
        }
        for pylon in built {
            if defenses[pylon.id]?.pylon == pylon { continue }
            defenses[pylon.id]?.model.root.removeFromParentNode()
            let sentry = SentryModel(art:art,level:pylon.level)
            sentry.root.name = "sentry:\(pylon.id)"
            place(sentry.root,at:pylon.point)
            inhabitants.addChildNode(sentry.root)
            defenses[pylon.id] = Defense(pylon:pylon,model:sentry,nextShot:phase+0.45)
        }

        if game.faerie && faerie == nil {
            let new = art.makeFaerie()
            new.name = "faerie"
            faerieCenter = player
            faerieArrival = phase
            let point = faerieCenter + [-2.8,-2.1]
            new.position = position(of: point, lift: 1.3)
            inhabitants.addChildNode(new)
            faerie = new
            faeriePoint = point
        } else if !game.faerie {
            faerie?.removeFromParentNode()
            faerie = nil
        }
        setNeedsDisplay()
    }

    private var frontGate: TrailPoint {
        TrailMap.ranchCenter - [0,TrailMap.pastureSize(game.pastureLevel).y]
    }

    private func syncFarmFeedback() {
        let count = game.residents.count
        if let capacity = game.pastureCapacity, count > capacity {
            if gateCount?.herd != count || gateCount?.capacity != capacity {
                crowdSign?.removeFromParentNode()
                let sign = art.fieldSign("\(count)/\(capacity)",color:0xFFD88E)
                sign.name = "crowdedGate"
                place(sign,at:frontGate,lift:2.1+Float(game.pastureLevel)*0.32)
                scenery?.root.addChildNode(sign)
                crowdSign = sign
                gateCount = (count,capacity)
            }
        } else if let sign = crowdSign {
            sign.removeFromParentNode(); crowdSign = nil; gateCount = nil
        }
        if let lodge = farmModels[.lodge] {
            let lamp = lodge.childNode(withName:"pairingLamp",recursively:false)
            let ready = !game.unseenPairings.isEmpty
            if ready && lamp == nil {
                let height = lodge.boundingBox.max.y
                let egg = art.oval(lodge,0xFFE8AE,0,height+0.25,0,0.20,0.29,0.20,glow:true)
                egg.name = "pairingLamp"
                art.hoop(egg,0xEFAF77,1.05,0.16,0,-0.28,0,glow:true)
            } else if let lamp, !ready { lamp.removeFromParentNode() }
        }

        let bonds = game.takeBondCelebrations()
        if !bonds.isEmpty {
            var labeled = Set<MoldKind>()
            for actor in actors.values.sorted(by:{ simd_distance_squared($0.position,player) < simd_distance_squared($1.position,player) }) {
                guard case .resident(let mold) = actor.creature, let level = bonds[mold.kind] else { continue }
                actor.bondLookUntil = phase+1.7
                actor.restUntil = phase+1.7
                if labeled.insert(mold.kind).inserted {
                    pop("♥ \(level)",over:position(of:actor.position,lift:0.6),color:0xFFB9CF)
                }
            }
        }
        tendEmptyTrough()
    }

    private func tendEmptyTrough() {
        guard game.herdHungry, let trough = farmModels[.trough], let lot = buildingLots[.trough] else {
            hungryVisitor = nil
            feedingPath.removeAll()
            return
        }
        if let visitor = hungryVisitor, actors[visitor.creature.name] !== visitor { hungryVisitor = nil }
        if let visitor = hungryVisitor {
            if simd_distance(visitor.position,feedingStop) < 0.33 {
                visitor.nudgeTarget = lot.center
                visitor.restUntil = phase+1
                if !UIAccessibility.isReduceMotionEnabled {
                    visitor.boop = 0.16
                    let rock = SCNAction.rotateBy(x:0,y:0,z:0.035,duration:0.13)
                    trough.runAction(.sequence([rock,rock.reversed()]),forKey:"nose")
                }
                hungryVisitor = nil
                feedingPath.removeAll()
                nextNudge = phase+12
                return
            }
            if phase < nextNudge { return }
            hungryVisitor = nil
        }
        guard phase >= nextNudge else { return }
        nextNudge = phase+5
        let side = lot.size/2 + [0.55,0.55]
        let stops = [lot.center+[side.x,0],lot.center-[side.x,0],lot.center+[0,side.y],lot.center-[0,side.y]]
        let candidates = actors.values.filter {
            if case .resident = $0.creature {
                return $0.contact == nil && $0.hatchStart == nil && drops[$0.creature.name] == nil
            }
            return false
        }.sorted { simd_distance_squared($0.position,lot.center) < simd_distance_squared($1.position,lot.center) }
        for visitor in candidates.prefix(3) {
            let nearest = stops.sorted { simd_distance_squared($0,visitor.position) < simd_distance_squared($1,visitor.position) }
            for stop in nearest where moldOpen(visitor,stop) {
                let path = TrailNavigation.leg(from:visitor.position,to:stop) { self.moldOpen(visitor,$0) }
                guard let end = path.last, simd_distance(end,stop) < 0.1 else { continue }
                hungryVisitor = visitor
                feedingStop = stop
                feedingPath = path
                nextNudge = phase+20
                return
            }
        }
    }

    private func stirEntranceOnApproach() {
        guard let entry = hideawayEntrance, let returned = game.finds.nextCatch[game.state.habitat],
              returned <= game.now, openAreas.contains(entry.area) else { entranceStirred = false; return }
        let distance = simd_length((player-entry.point)*entry.metric)
        if distance > 5.2 { entranceStirred = false }
        guard distance < 3.8, !entranceStirred,
              let door = scenery?.root.childNode(withName:"hideaway",recursively:false) else { return }
        entranceStirred = true
        if UIAccessibility.isReduceMotionEnabled {
            pop("✦",over:position(of:entry.point,lift:0.4),color:0xFFE4AF)
        } else {
            let twitch = SCNAction.rotateBy(x:0,y:0,z:0.045,duration:0.12)
            door.runAction(.sequence([twitch,twitch.reversed(),twitch.reversed(),twitch]),forKey:"return")
            burst(at:position(of:entry.point,lift:0.5),color:game.state.habitat.secret.light,power:0.35)
        }
    }

    private func load(_ site: TrailSite) {
        closeSentry()
        clearCatch()
        controls.gateOffer = nil
        controls.atSecretDoor = false
        rabbitMarker = nil
        takeoffHeight = nil; hopTime = 1; lastStone = nil
        farmLevels.removeAll(); farmModels.removeAll(); buildingLots.removeAll()
        cloverBed = nil; feedPile = nil
        crowdSign = nil; gateCount = nil; hungryVisitor = nil; feedingPath = []; entranceStirred = false
        constructionFocus = nil
        buildingReveal = nil
        constructionPan = 0
        fenceLevel = -1
        scenery?.root.removeFromParentNode()
        inhabitants.childNodes.forEach { $0.removeFromParentNode() }
        drops.removeAll(); deliveries.removeAll(); arrivalsInView.removeAll(); lastDrop = 0; boardAfterUnpacking = false; flapAngle = 0
        grazingCount = 0
        grazingElapsed = 0
        actors.removeAll()
        observedStray = game.farm.stray
        nextBump = phase+3
        enemies.removeAll()
        defenses.removeAll()
        faerie = nil
        clickTarget = nil
        motion = .zero
        waypoints = []
        velocity = .zero
        gait = KeeperGait()
        priorGates = nil
        zapperAction = nil
        nextZap = 0
        observedRun = game.riftJourney.runID
        sanctuary = nil
        map = TrailMap.make(site)
        hideawayEntrance = map.secretEntrance
        openAreas = Set(map.areas.map(\.id).filter { map.access(to:$0,gates:game.expedition.gates) })
        cameraState = nil
        player = map.start
        facing = site == .field(.rift) ? .pi : 0.18
        if site == .field(.rift) && (controls.spawnAtRift || game.riftJourney.pendingVision) {
            player = map.riftPortal + [0, 3.8]
            facing = .pi
            zoom = closeZoom
            arrivalHold = 0
            controls.spawnAtRift = false
        }
        game.setRiftCrown(map.onRiftCrown(player))
        let habitat = game.state.habitat
        let scene = art.planetScenery(map,habitat:habitat,sentries:game.pylons(at:site).map(\.point))
        if habitat == .rift {
            sanctuary = RiftSanctuary(map: map, art: art, root: scene.root, released: game.riftJourney.released)
        }
        scenery = scene
        func index(_ obstacles: [TrailObstacle]) -> [SIMD2<Int32>:[TrailObstacle]] {
            var cells: [SIMD2<Int32>:[TrailObstacle]] = [:]
            for obstacle in obstacles {
                let margin = (obstacle.radius+0.65)/obstacle.metric
                for x in Int32(floor((obstacle.at.x-margin.x)/4))...Int32(floor((obstacle.at.x+margin.x)/4)) {
                    for z in Int32(floor((obstacle.at.y-margin.y)/4))...Int32(floor((obstacle.at.y+margin.y)/4)) {
                        cells[[x,z],default:[]].append(obstacle)
                    }
                }
            }
            return cells
        }
        solidsByCell = index(scene.obstacles)
        stoneCells = index(scene.lowStones)
        hopTime = 1
        lastStone = nil
        trailScene.rootNode.insertChildNode(scene.root, at:0)
        canopies = scene.cover.compactMap { node in
            guard let geometry = node.geometry else { return nil }
            let (low,high) = geometry.boundingBox
            let a = SIMD3<Float>(low), b = SIMD3<Float>(high)
            let center = node.simdConvertPosition((a+b)*0.5,to:nil)
            let radius = simd_length((b-a)*0.5*node.simdScale)
            return (node,center,radius)
        }
        let style = site.lighting
        sky.node.isHidden = false
        weather = PlanetWeather(map:map,habitat:habitat)
        if let weather { scene.root.addChildNode(weather.root) }
        trailScene.background.contents = pigment(0x405578)
        trailScene.fogStartDistance = 450
        trailScene.fogEndDistance = 600
        dockedShip?.removeFromParentNode()
        let ship = art.seedship()
        place(ship,at:map.dock,yaw:0.24)
        trailScene.rootNode.addChildNode(ship)
        dockedShip = ship
        keeperYaw = facing
        motes?.removeFromParentNode()
        let wind = art.windSeeds(style.motes)
        trailScene.rootNode.addChildNode(wind)
        motes = wind
        equipKeeper()
        focus = cameraFocus
        setCamera(at: focus)
        updateAtmosphere(force:true)
        fadeCover(dt:1)
    }

    private func equipKeeper() {
        keeper?.root.removeFromParentNode()
        hurtGeometry.removeAll()
        hurtUntil = nil
        let look = game.keeperLook
        keeperAppearance = look
        let body = art.keeper(look)
        if body.flies {
            hopTime = 1
            takeoffHeight = nil
            lastStone = nil
        }
        let grounding = SCNPlane(width: 1.18,height: 0.85)
        grounding.firstMaterial = Self.shadowStyle
        let shadow = SCNNode(geometry: grounding)
        shadow.eulerAngles.x = -.pi/2
        shadow.position.y = 0.032
        shadow.castsShadow = false
        body.root.addChildNode(shadow)
        keeperShadow = shadow
        body.root.position = position(of: player)
        body.root.simdScale = .init(repeating:KeeperGait.modelScale)
        body.root.simdOrientation = PlanetSurface.frame(player)*simd_quatf(angle:facing,axis:[0,1,0])
        inhabitants.addChildNode(body.root)
        keeper = body
    }

    private func frameConstruction(of model: SCNNode) {
        let (low, high) = model.boundingBox
        let center = model.simdConvertPosition((SIMD3<Float>(low) + SIMD3<Float>(high)) / 2, to:nil)
        let point = PlanetSurface.chart(center, near:player.y)
        let target = SIMD3<Float>(point.x, simd_length(center) - PlanetSurface.radius, point.y)
        buildingReveal?.isPaused = false
        buildingReveal = model
        model.isPaused = true
        constructionFocus = target
        zoomGoal = nil
        arrivalHold = UIAccessibility.isReduceMotionEnabled ? 1.6 : 2.75
        if UIAccessibility.isReduceMotionEnabled {
            focus = target
            constructionPan = 1
            setCamera(at:target)
        }
    }

    private var cameraFocus: SIMD3<Float> {
        if let constructionFocus { return constructionFocus }
        let y = map.surface(at:player,accessible:openAreas.contains)?.height(at:player) ?? 0
        let target = player-compassDown*min(2.55,1.55*zoom)
        return [target.x, y+0.93, target.y]
    }

    private func position(of point: TrailPoint, lift: Float = 0) -> SCNVector3 {
        SCNVector3(PlanetSurface.point(point,ground(point)+lift))
    }

    private func play(_ cue: RanchSound.Cue, at source: TrailPoint) {
        RanchSound.shared.play(cue,volume:cue.volume(from:source,to:player))
    }

    private func ground(_ point: TrailPoint) -> Float {
        map.surface(at:point,inset:0,accessible:openAreas.contains)?.height(at:point) ?? map.area(at:point).elevation(at:point)
    }

    private func place(_ node: SCNNode, at point: TrailPoint, lift: Float = 0, yaw: Float = 0) {
        PlanetSurface.place(node, at:point, height:ground(point)+lift, yaw:yaw)
    }

    private func insert(_ creature: Creature, hatchNear: TrailPoint? = nil) {
        let source: SCNNode
        if let model = templates[creature.kind] { source = model } else {
            source = art.mold(creature.kind)
            templates[creature.kind] = source
        }
        let node = source.clone()
        node.name = "mold:\(creature.name)"
        var home: TrailPoint
        switch creature {
        case .resident(let mold):
            let bytes = mold.id.uuid
            let u = Float(bytes.0)/255, v = Float(bytes.1)/255
            let size = TrailMap.pastureSize(game.pastureLevel)-[1.2,1.2]
            let candidate = hatchNear ?? TrailMap.ranchCenter + (TrailPoint(u,v)*2-[1,1])*size*0.8
            home = open(candidate) ? candidate : TrailMap.ranchCenter + [0,(v-0.5)*2.4]
            if let drop = drops[mold.id.uuidString] {
                let inward = TrailMap.ranchCenter-player
                let yaw = simd_length_squared(inward)>0.02 ? atan2(inward.x,inward.y) : facing
                for j in 0..<14 {
                    let angle = yaw + sin(Float(drop.index)*2.4+Float(j)*1.7)*1.43
                    let radius = 1.35+0.95*abs(cos(Float(drop.index+j)*1.91))
                    let p = player+TrailPoint(sin(angle),cos(angle))*radius
                    if map.inPasture(p,level:game.pastureLevel,inset:0.62) && open(p,clearance:0.54) { home = p; break }
                }
            }
        case .wild(let nest):
            home = nest.position
        }
        func spawnClear(_ p: TrailPoint) -> Bool {
            if case .wild(let nest) = creature, !wildFooting(nest,at:p) { return false }
            if case .wild(let nest) = creature, nest.id.hasPrefix("stray."),
               map.inPasture(p,level:game.pastureLevel,inset:-0.4) { return false }
            return open(p,clearance:0.48) && !(scenery?.lowStones.contains { simd_distance($0.at,p)<$0.radius+0.30 } ?? false)
        }
        if !spawnClear(home) {
            findHome: for ring in 1...8 {
                for i in 0..<16 {
                    let t = Float(i)*0.392699
                    let p = home + TrailPoint(cos(t),sin(t))*Float(ring)*0.33
                    if case .resident = creature, !map.inPasture(p,level:game.pastureLevel,inset:0.65) { continue }
                    if spawnClear(p) { home = p; break findHome }
                }
            }
        }
        let hidingPlace: HidingPlace?
        if case .wild(let nest) = creature, nest.behavior != .hopper {
            if nest.behavior == .canopy,
               let plant = scenery?.root.childNode(withName:"canopy:\(nest.id)",recursively:false) {
                let motion = plant.childNode(withName:"loose-rubble",recursively:false) ?? plant
                hidingPlace = .canopy(plant,motion:motion,rest:motion.simdOrientation)
                coverSettled = false
            } else {
                let mound = art.burrow(tint:game.state.habitat.palette.path)
                place(mound,at:home,lift:0.035)
                mound.name = node.name
                inhabitants.addChildNode(mound)
                hidingPlace = .burrow(mound)
            }
        } else {
            hidingPlace = nil
        }
        let shadow = SCNNode()
        if creature.kind != .invisible {
            let shader = SCNPlane(width:1.70,height:1.55)
            shader.firstMaterial = Self.shadowStyle
            shadow.geometry = shader
        }
        shadow.eulerAngles.x = -.pi / 2
        shadow.castsShadow = false
        shadow.position = position(of: home,lift:0.022)
        shadow.isHidden = hidingPlace != nil || drops[creature.name] != nil
        node.position = position(of:home)
        node.simdOrientation = PlanetSurface.frame(home)
        node.isHidden = hidingPlace != nil || drops[creature.name] != nil
        inhabitants.addChildNode(node)
        inhabitants.addChildNode(shadow)
        actors[creature.name] = Actor(creature:creature,node:node,shadow:shadow,hidingPlace:hidingPlace,home:home)
    }

    private static let shadowStyle: SCNMaterial = {
        let texture = UIGraphicsImageRenderer(size: .init(width: 64, height: 64)).image { context in
            let stops = [pigment(0x211D36, alpha: 0.40).cgColor, UIColor.clear.cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops, locations: [0,1]) else { return }
            let center = CGPoint(x:32,y:32)
            context.cgContext.drawRadialGradient(gradient,startCenter:center,startRadius:3,endCenter:center,endRadius:32,options:[])
        }
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = texture
        material.writesToDepthBuffer = false
        return material
    }()

    private func wormPrey(in area: Int) -> [Actor] {
        actors.values.filter { actor in
            guard actor.revealHop == nil, actor.contact == nil, actor.hatchStart == nil,
                  drops[actor.creature.name] == nil, actor !== catchAction?.actor,
                  !map.onRiftCrown(actor.position), map.area(at:actor.position).id == area else { return false }
            switch actor.creature {
            case .wild(let nest): return !nest.id.hasPrefix("stray.")
            case .resident(let mold): return wormPreyKinds.contains(mold.kind)
            }
        }
    }

    private func insert(_ worm: RiftWorm) {
        let area = map.area(at:player).id
        let level = game.pastureLevel
        let visibleBounds = bounds.insetBy(dx:bounds.width*0.10,dy:bounds.height*0.20)
        let spawn = TrailNavigation.wormBurrow(near:wormPrey(in:area).map(\.position),awayFrom:player) { point, prey in
            !map.onRiftCrown(point) && open(point,clearance:0.48) && map.area(at:point).id == area
                && map.inPasture(point,level:level) == map.inPasture(prey,level:level)
                && enemies.values.allSatisfy { simd_distance($0.position,point) > 2 }
                && TrailNavigation.isClear(from:point,to:prey) { !map.onRiftCrown($0) && open($0) }
        } onScreen: { point in
            let world = position(of:point,lift:worm.size.scale*1.35)
            let surface = SIMD3<Float>(world)
            guard simd_dot(surface,cameraRig.simdPosition-surface) > 0 else { return false }
            let head = projectPoint(world)
            return (0..<1).contains(head.z) && visibleBounds.contains(CGPoint(x:CGFloat(head.x),y:CGFloat(head.y)))
        }
        guard let spawn else { game.delayWorm(worm.id); return }
        let site = spawn.point
        let model = art.worm()
        let body = model.root
        body.name = "worm:\(worm.id.uuidString)"
        place(body,at:site,lift:-1.24 * worm.size.scale)
        let scale = worm.size.scale
        body.scale = .init(scale,scale,scale)
        inhabitants.addChildNode(body)
        openWormHole(at: site, scale: worm.size.scale)
        let segments = min(8, worm.maxHealth)
        let pips = (0..<segments).map { index in
            let stride = min(0.19, 1.2 / Float(segments))
            let x = (Float(index) - Float(segments - 1) / 2) * stride
            let pip = art.oval(body, 0xFFDB9D, x, 1.39, 0.35, stride * 0.36, 0.047, 0.042, glow: true)
            pip.castsShadow = false
            return pip
        }
        let enemy = Enemy(model:model,worm:worm,pips:pips,position:site,risesAt:phase + Enemy.riseDuration)
        let toward = spawn.prey-site
        if simd_length(toward) > 0.1 {
            let direction = simd_normalize(toward)
            enemy.angle = atan2(direction.x,direction.y)
            for step in 1...5 {
                let p = site + direction * (Float(step)*0.16*scale)
                guard !map.onRiftCrown(p), open(p) else { break }
                enemy.landing = p
            }
        }
        enemies[worm.id] = enemy
        play(.wormArrival, at:site)
    }

    private func openWormHole(at point: TrailPoint, scale: Float) {
        let tint: UInt32 = switch map.site {
        case .ranch: 0x9E7B6F
        case .field(let habitat): habitat.palette.path
        }
        let hole = art.wormHole(tint: tint)
        hole.name = "worm-burrow"
        place(hole,at:point)
        hole.scale = .init(scale * 0.22, 0.82, scale * 0.22)
        hole.castsShadow = false
        inhabitants.addChildNode(hole)
        let expand = SCNAction.scale(to: CGFloat(scale),duration:0.18)
        expand.timingMode = .easeOut
        let settle = SCNAction.group([.scale(to:0.05,duration:0.45),.fadeOut(duration:0.34)])
        hole.runAction(.sequence([expand,.wait(duration:0.78),settle,.removeFromParentNode()]))
        burst(at: hole.position, color: tint, power: scale * 0.72)
    }

    private func removeEnemy(_ id: UUID, burrowing: Bool) {
        guard let enemy = enemies.removeValue(forKey: id) else { return }
        enemy.node.name = nil
        if burrowing {
            openWormHole(at: enemy.position, scale: enemy.worm.size.scale)
            enemy.pips.forEach { $0.isHidden = true }
            let down = PlanetSurface.frame(enemy.position).act([0,-enemy.worm.size.scale*1.51,0])
            let sink = SCNAction.move(by:SCNVector3(down),duration:0.61)
            sink.timingMode = .easeIn
            let tuck = SCNAction.scale(by:0.66,duration:0.54)
            enemy.node.runAction(.sequence([.group([sink,tuck]),.removeFromParentNode()]))
        } else {
            let center = position(of:enemy.position,lift:0.53*enemy.worm.size.scale)
            let shock = art.hoop(inhabitants,0xFFBE79,0.58,0.081,center.x,center.y,center.z,glow:true)
            shock.simdOrientation = PlanetSurface.frame(enemy.position)
            shock.castsShadow = false
            let reduced = UIAccessibility.isReduceMotionEnabled
            shock.runAction(.sequence([.group([.scale(by:reduced ? 1.15 : 3.1,duration:0.32),.fadeOut(duration:0.34)]),.removeFromParentNode()]))
            enemy.node.removeFromParentNode()
            if !reduced {
                for (i,part) in (enemy.model.segments+[enemy.model.head]).enumerated() {
                    let origin = part.position
                    let start = enemy.node.simdTransform * SIMD4<Float>(origin.x,origin.y,origin.z,1)
                    part.removeFromParentNode()
                    inhabitants.addChildNode(part)
                    part.simdPosition = [start.x,start.y,start.z]
                    part.simdOrientation = enemy.node.simdOrientation
                    let angle = Float(i)*2.4+enemy.angle, scale = enemy.worm.size.scale
                    let drift = PlanetSurface.frame(enemy.position).act(SIMD3<Float>(cos(angle),0.81,sin(angle))*scale)
                    part.runAction(.sequence([.group([.move(by:SCNVector3(drift),duration:0.30),
                        .rotateBy(x:0.8,y:0.4,z:Double(cos(angle)),duration:0.30),.scale(to:0.13,duration:0.34),
                        .fadeOut(duration:0.38)]),.removeFromParentNode()]))
                }
                burst(at:center,color:0xFF9CC6,power:1.4*enemy.worm.size.scale)
            }
            play(.wormBurst, at:enemy.position)
        }
    }

    private func frame(at time: TimeInterval) {
        guard frameDriver != nil else { return }
        guard let previous = lastFrame else { lastFrame = time; return }
        guard time > previous else { return }
        let elapsed = Float(time - previous)
        let dt = min(0.073,elapsed)
        lastFrame = time
        if let flight {
            if flight.advance(elapsed,camera:cameraRig) {
                flight.finish()
                self.flight = nil
                controls.inFlight = false
                inhabitants.isHidden = false
                sky.node.isHidden = false
                trailScene.background.contents = pigment(0x405578)
                zoom = closeZoom
                zoomGoal = nil
                arrivalHold = 0
                sync()
                cameraState = nil
                setCamera(at:focus)
                updateAtmosphere(force:true)
            }
            return
        }
        if showStarfall {
            if starLanding == nil { beginStarfall() }
            if let starLanding, starLanding.advance(elapsed, camera: cameraRig, sky: sky.node) {
                finishStarfall(starLanding)
            }
            return
        }
        phase += dt
        sanctuary?.animate(at: phase, reduced: UIAccessibility.isReduceMotionEnabled)
        if riftRelease != nil { animateCrystalRelease(); return }
        if let hurtUntil, phase >= hurtUntil {
            for part in hurtGeometry { part.node.geometry = part.normal }
            self.hurtUntil = nil
        }
        if let faintedAt { recoverKeeper(age:phase-faintedAt); return }
        updateAtmosphere()
        if let reveal = buildingReveal, reveal.isPaused {
            if let target = constructionFocus, simd_distance_squared(focus,target) < 0.013,
               constructionPan > 0.99 {
                reveal.isPaused = false
                play(.construction, at:[target.x,target.z])
            }
        } else if arrivalHold > 0 {
            arrivalHold -= dt
            if buildingReveal == nil, constructionFocus != nil, !waypoints.isEmpty || motion != .zero || !enemies.isEmpty { arrivalHold = 0 }
            if arrivalHold <= 0 {
                if constructionFocus == nil { zoomGoal = closeZoom }
                let cutBack = buildingReveal != nil && UIAccessibility.isReduceMotionEnabled
                buildingReveal = nil
                constructionFocus = nil
                if cutBack { constructionPan = 0; focus = cameraFocus }
            }
        }
        if let goal = zoomGoal {
            zoom += (goal-zoom)*min(1,dt*2.65)
            if abs(goal-zoom)<0.014 { zoom = goal; zoomGoal = nil }
        }
        if phase >= nextSync {
            nextSync = phase + 0.30
            if map.inPasture(player,level:game.pastureLevel) {
                unpackCatch()
                if game.restAtHome() {
                    pop("♥ +1",over:position(of:player,lift:1.22),color:0xFFADC4)
                    UIAccessibility.post(notification:.announcement,argument:String(localized: "Keeper health: \(game.health) of \(RanchGame.maxKeeperHealth)"))
                }
            }
            sync()
            if flight != nil { return }
        }
        let previousPosition = player
        moveKeeper(dt: dt)
        if let sanctuary {
            game.setRiftCrown(map.onRiftCrown(player))
            sanctuary.glitchOnContact(from: previousPosition, to: player, at: phase)
        }
        checkRiftThreshold(from: previousPosition)
        fadeCover(dt: dt)
        animateMolds(dt:dt)
        foliageElapsed += dt
        if foliageElapsed >= 1.0/30 {
            var contacts: [TrailPoint] = []
            if zoom < 3.5 {
                contacts.append(player)
                for actor in actors.values where actor.revealed && simd_distance_squared(actor.position,player)<196 {
                    contacts.append(actor.position)
                }
            }
            scenery?.foliage?.update(contacts:contacts,dt:foliageElapsed,reduced:UIAccessibility.isReduceMotionEnabled)
            foliageElapsed = 0
        }
        animateWorms(dt:dt)
        if controls.fainting { return }
        fireKeeperZapper()
        fireSentries(dt:dt)
        if let faerie {
            let age = phase-faerieArrival, swing = -cos(age*0.81)
            let glide = swing*(1.5-0.5*swing*swing)
            let xy = faerieCenter + [2.8*glide,-2.1+sin(age*0.85)*0.85]
            faeriePoint = xy
            place(faerie,at:xy,lift:1.36 + sin(phase*4.1)*0.24,yaw:sin(phase*1.7)*0.42)
        }
        if phase >= nextContext {
            nextContext = phase + 0.11
            updateContext()
        }
    }

    private func beginStarfall() {
        let center = TrailMap.ranchCenter
        let candidates: [TrailPoint] = [[0,-1.2], [0.8,-1.2], [-0.8,-1.2], [0,0.6], [0.9,0.7], [-0.9,0.7]]
        let point = candidates.map { center + $0 }.first { point in
            open(point, clearance: 0.64)
                && !(scenery?.lowStones.contains { simd_distance($0.at,point) < $0.radius+0.35 } ?? false)
        } ?? center
        let landing = StarMoldLanding(point: point, height: ground(point), scene: trailScene, art: art,
                                      reduced: UIAccessibility.isReduceMotionEnabled)
        starLanding = landing
        inhabitants.addChildNode(landing.stage)
        clickTarget = nil
        waypoints.removeAll()
        motion = .zero
        velocity = .zero
        aimLights(at: PlanetSurface.point(point, ground(point)))
    }

    private func finishStarfall(_ landing: StarMoldLanding) {
        landing.finish(sky: sky.node)
        starLanding = nil
        cameraState = nil
        setCamera(at: focus)
        updateAtmosphere(force: true)
        if let star = game.landStarMold() {
            arrivalsInView.insert(star.id)
            insert(.resident(star), hatchNear: landing.point)
        }
    }

    private func moveKeeper(dt: Float) {
        let oldHeight = ground(player)
        let metric = PlanetSurface.metric(at:player,height:oldHeight)
        let input = min(1,simd_length(motion))
        let dragging = input > 0.055
        let speed = KeeperGait.jogSpeed + (KeeperGait.runSpeed-KeeperGait.jogSpeed)*input
        var wantedVelocity = dragging ? motion*(speed/input) : .zero
        if !dragging {
            while let next = waypoints.first, simd_length((next-player)*metric) < 0.065 { waypoints.removeFirst() }
            if let target = waypoints.first {
                let delta = (target-player)*metric
                let distance = simd_length(delta)
                let pace = waypoints.count == 1 ? min(KeeperGait.jogSpeed,sqrt(50*distance)) : KeeperGait.jogSpeed
                wantedVelocity = delta*(pace/distance)
            }
        }
        if catchAction != nil { wantedVelocity = .zero }
        let change = wantedVelocity-velocity
        let magnitude = simd_length(change)
        let acceleration: Float = simd_length_squared(wantedVelocity) < 0.01 ? 32 : 27
        if magnitude > 0.001 { velocity += change * min(1,acceleration*dt/magnitude) }
        else { velocity = wantedVelocity }
        var displacement = velocity*dt
        if !dragging, let next = waypoints.first, catchAction == nil {
            let delta = (next-player)*metric, length = simd_length(delta)
            if length > 0.001 {
                displacement = delta*min(1,simd_length(velocity)*dt/length)
                velocity = displacement/max(dt,0.001)
            }
        }
        if !dragging && waypoints.isEmpty { displacement = .zero }
        let old = player
        let chartStep = displacement/metric
        let slices = max(1,Int(ceil(simd_length(chartStep)/0.22)))
        for _ in 0..<slices { player = advance(from:player,delta:chartStep/Float(slices)) }
        let traveled = (player-old)*metric
        let moved = simd_length(traveled)
        let elevation = ground(player)
        if keeper?.flies != true, moved > 0.001, hopTime >= 0.44 {
            let ahead = player + (traveled/moved)*0.34/metric
            let lip = open(ahead) ? ground(ahead)-oldHeight : 0
            if abs(elevation-oldHeight)>0.20 || abs(lip)>0.25 && abs(lip)<1.65 {
                hopTime = 0
                takeoffHeight = oldHeight
            }
        }
        if moved > 0.001 { facing = atan2(traveled.x,traveled.y) }
        if let action = zapperAction, let enemy = enemies[action.target] {
            let delta = (enemy.position-player)*metric
            if simd_length_squared(delta) > 0.01 { facing = atan2(delta.x,delta.y) }
        }
        if let action = catchAction {
            let v = (action.actor.position-player)*metric
            if simd_length_squared(v)>0.001 { facing = atan2(v.x,v.y) }
        }
        gait.advance(distance:moved,dt:dt)
        guard let keeper else { return }
        let reduced = UIAccessibility.isReduceMotionEnabled
        let lift = keeper.flies ? 0 : hopHeight(dt:dt,moved:moved,elevation:elevation,metric:metric)
        keeper.root.simdPosition = PlanetSurface.point(player,elevation+lift)
        keeperShadow?.position.y = 0.032-lift/KeeperGait.modelScale
        let diff = atan2(sin(facing-keeperYaw), cos(facing-keeperYaw))
        keeperYaw += diff * min(dt*14,1)
        keeper.root.simdOrientation = PlanetSurface.frame(player)*simd_quatf(angle:keeperYaw,axis:[0,1,0])
        func foot(_ index: Int) -> KeeperStep {
            let step = gait.foot(index)
            let x: Float = index == 0 ? -KeeperGait.halfStance : KeeperGait.halfStance
            let yaw = keeperYaw
            let z = 0.019+step.forward
            let offset = TrailPoint(x*cos(yaw)+z*sin(yaw),z*cos(yaw)-x*sin(yaw))
            let point = player + offset * KeeperGait.modelScale/metric
            let slope = (ground(point)-elevation)/KeeperGait.modelScale
            return KeeperStep(forward:step.forward,lift:step.lift+slope+min(0.10,lift*0.12),roll:step.roll)
        }
        keeper.pose(gait,feet:[foot(0),foot(1)],reducedMotion:reduced)
        let age = zapperAction.map { phase - $0.startedAt }
        keeper.zapper.isHidden = age == nil
        keeper.net.grip.isHidden = catchAction == nil
        if let age {
            let raise = min(1,max(0,age / 0.115))
            let lower = min(1,max(0,(0.44 - age) / 0.125))
            let kick = max(0,1 - abs(age - 0.147) / 0.036)
            let draw = min(raise,lower)
            keeper.elbows[1].eulerAngles.x = 0
            keeper.arms[1].eulerAngles.x = -1.49 * draw - (reduced ? 0 : kick * 0.22)
            keeper.arms[1].eulerAngles.z = 0.28 - 0.18 * draw
        }
        animateCatch()
        let wanted = cameraFocus
        focus += (wanted-focus) * min(dt * 9.5,1)
        let pan: Float = constructionFocus == nil ? 0 : 1
        constructionPan += (pan-constructionPan) * min(dt * 9.5,1)
        if abs(pan-constructionPan) < 0.001 { constructionPan = pan }
        setCamera(at:focus)
    }

    private func fadeCover(dt: Float) {
        guard !coverSettled else { return }
        coverSettled = true
        let avatar = position(of:player,lift:0.94)
        let eyePoint = SIMD3<Float>(avatar.x,avatar.y,avatar.z)
        let toCamera = cameraRig.simdWorldPosition-eyePoint
        let sight = simd_normalize(toCamera)
        let distanceToCamera = simd_length(toCamera)
        for canopy in canopies {
            let difference = canopy.center-eyePoint
            let along = simd_dot(difference,sight)
            let nearest = min(distanceToCamera,max(0,along))
            let clearance = canopy.radius+0.60
            let onScreen = zoom < 3.6 && along+canopy.radius > 0
                && simd_length_squared(difference-sight*nearest) < clearance*clearance
            let target: CGFloat
            if onScreen, canopy.node.name?.hasPrefix("islet-landmark:") == true {
                let node = canopy.node
                let from = node.convertPosition(cameraRig.worldPosition,from:nil)
                let to = node.convertPosition(avatar,from:nil)
                let hits = node.hitTestWithSegment(from:from,to:to,options:[
                    SCNHitTestOption.boundingBoxOnly.rawValue:true, SCNHitTestOption.ignoreHiddenNodes.rawValue:false
                ])
                target = hits.isEmpty ? 1 : 0.32
            } else if onScreen, let name = canopy.node.name, name.hasPrefix("canopy:"),
               actors[String(name.dropFirst(7))]?.revealed == false {
                target = 0.45
            } else {
                target = onScreen ? 0 : 1
            }
            let opacity = canopy.node.opacity
            if abs(opacity-target) > 0.012 {
                canopy.node.opacity = opacity + (target-opacity)*CGFloat(min(1,dt*9.7))
                coverSettled = false
            } else if opacity != target {
                canopy.node.opacity = target
            }
        }
    }

    private func nearbyStones(at point: TrailPoint) -> [TrailObstacle] {
        stoneCells[[Int32(floor(point.x/4)),Int32(floor(point.y/4))]] ?? []
    }

    private func hopHeight(dt: Float, moved: Float, elevation: Float, metric: TrailPoint) -> Float {
        hopTime += dt
        let ahead = player + velocity*0.08/metric
        let near = nearbyStones(at:ahead).first { simd_distance($0.at,ahead)<$0.radius+0.23 }
        if let stone = near, lastStone != stone.at, moved > 0.005, hopTime > 0.42 {
            lastStone = stone.at
            takeoffHeight = nil
            hopTime = 0
        }
        if let lastStone, simd_distance(player,lastStone)>1.15 { self.lastStone = nil }
        let t = min(1,hopTime/0.44)
        let arc = 4*t*(1-t)*(UIAccessibility.isReduceMotionEnabled ? 0.42 : 0.74)
        let support = nearbyStones(at:player).reduce(Float(0)) { best, stone in
            let d = simd_distance(player,stone.at)/stone.radius
            return max(best,d < 1 ? 0.36*sqrt(1-d*d) : 0)
        }
        return max(arc+max(0,(takeoffHeight ?? elevation)-elevation)*(1-t),support)
    }

    private func overlapsBuilding(_ point: TrailPoint, clearance: Float) -> Bool {
        buildingLots.values.contains { $0.overlaps(point, clearance: clearance) }
    }

    private func clearBuildSite() {
        let towardYard = TrailMap.ranchCenter-player
        let heading = atan2(towardYard.y,towardYard.x)
        for ring in 1...18 {
            for i in 0..<24 {
                let angle = heading + Float(i)*Float.pi/12
                let p = player + TrailPoint(cos(angle),sin(angle))*(0.17*Float(ring))
                guard map.inPasture(p,level:game.pastureLevel,inset:0.35), open(p,clearance:0.38) else { continue }
                player = p
                waypoints.removeAll()
                velocity = .zero
                clickTarget = nil
                return
            }
        }
        if open(map.start,clearance:0.38) {
            player = map.start
            waypoints.removeAll()
            velocity = .zero
            clickTarget = nil
        }
    }

    private func open(_ point: TrailPoint, clearance: Float = 0.18) -> Bool {
        guard !map.riftRockFace(at: point) else { return false }
        let p = point-TrailMap.ranchCenter, r = TrailMap.pastureSize(fenceLevel < 0 ? game.pastureLevel : fenceLevel)
        let rail = 0.12+clearance
        if abs(abs(p.x)-r.x)<rail && abs(p.y)<=r.y+clearance { return false }
        if abs(abs(p.y)-r.y)<rail && abs(p.x)<=r.x+clearance && abs(p.x)>1.21-clearance { return false }
        if abs(p.x)<8 && abs(p.y)<6 && overlapsBuilding(point,clearance:max(0.30,clearance)) { return false }
        let bucket = SIMD2<Int32>(Int32(floor(point.x/4)),Int32(floor(point.y/4)))
        if solidsByCell[bucket]?.contains(where:{ $0.blocks(point,clearance:clearance) }) == true { return false }
        return map.surface(at:point,accessible:openAreas.contains) != nil
    }

    private func travelPath(to target: TrailPoint, requireComplete: Bool = false) -> [TrailPoint] {
        var stops: [TrailPoint] = [], last = player
        for bank in map.route(from:player,to:target,pastureLevel:game.pastureLevel) {
            if simd_distance(last,bank)<0.08 { continue }
            let leg = TrailNavigation.leg(from:last,to:bank) { self.open($0) }
            guard let end = leg.last else { return requireComplete ? [] : stops }
            stops += leg
            last = end
        }
        return stops
    }

    private func moldOpen(_ actor: Actor,_ point: TrailPoint) -> Bool {
        if case .resident = actor.creature, !map.inPasture(point,level:fenceLevel,inset:0.65) { return false }
        if case .wild(let nest) = actor.creature, !wildFooting(nest,at:point) { return false }
        if case .wild(let nest) = actor.creature, nest.id.hasPrefix("stray."),
           map.inPasture(point,level:fenceLevel,inset:-0.4) { return false }
        guard open(point,clearance:0.46) else { return false }
        return !nearbyStones(at:point).contains { simd_distance_squared($0.at,point) < ($0.radius+0.28)*($0.radius+0.28) }
    }

    private func wildFooting(_ nest: WildNest, at point: TrailPoint) -> Bool {
        let area = map.areas[nest.area]
        return !area.isCompact || area.supportsWildMold(at:point)
    }

    private func advance(from point: TrailPoint, delta: TrailPoint) -> TrailPoint {
        guard simd_length_squared(delta) > 0.00001 else { return point }
        let attempted = point + delta
        if open(attempted) { return attempted }
        let x = point + [delta.x,0], z = point + [0,delta.y]
        if abs(delta.x) > 0.001 && open(x) { return x }
        if abs(delta.y) > 0.001 && open(z) { return z }
        return point
    }

    private func unpackCatch() {
        guard keeper != nil, catchAction == nil, game.netCount > 0 else { return }
        deliveries.append(contentsOf:game.deliverCatch().map(\.id))
    }

    private func scheduleDrops() {
        guard !deliveries.isEmpty else { return }
        let visible = deliveries.filter(arrivalsInView.contains)
        deliveries.removeAll()
        let spacing: Float = min(0.23,max(0.06,1.7/Float(max(1,visible.count))))
        for (i,id) in visible.enumerated() {
            lastDrop = max(phase+0.10,lastDrop+spacing)
            drops[id.uuidString] = PackDrop(begins:lastDrop,index:i)
        }
    }

    private func finishBoardingIfReady() {
        guard boardAfterUnpacking, deliveries.isEmpty, drops.isEmpty else { return }
        boardAfterUnpacking = false
        if targetIsClose(.ship) { onOpenPanel(.map) }
    }

    private func animateDrop(_ actor: Actor) -> Bool {
        let id = actor.creature.name
        guard var drop = drops[id], let keeper else { return false }
        let age = phase-drop.begins
        guard age >= 0 else { return true }
        if drop.origin == nil {
            drop.origin = keeper.body.simdConvertPosition([0,1.33,-0.39],to:inhabitants)
            drops[id] = drop
            actor.node.isHidden = false
            actor.shadow.isHidden = false
            if drop.index.isMultiple(of:3) { play(.boop, at:player) }
        }
        let reduced = UIAccessibility.isReduceMotionEnabled
        let t = min(1,age/(reduced ? 0.40 : 0.65))
        let end = PlanetSurface.point(actor.position,ground(actor.position))
        let up = simd_normalize(end)
        let spread = t*t*(3-2*t)
        let arc = 4*t*(1-t)*(reduced ? 0.28 : 1.05+Float(drop.index%3)*0.16)
        let origin = drop.origin ?? end
        actor.node.simdPosition = origin+(end-origin)*spread+up*arc
        let settle = min(1,max(0,(age-(reduced ? 0.40 : 0.65))/0.18))
        let squash = sin(settle*Float.pi)*(reduced ? 0.07 : 0.23)
        let grow: Float = 0.08+0.62*min(1,t*2.9)
        actor.node.simdScale = SIMD3<Float>(1+squash,1-squash,1+squash)*grow
        let frame = PlanetSurface.frame(actor.position)
        actor.node.simdOrientation = frame*simd_quatf(angle:actor.yaw,axis:[0,1,0])
            * simd_quatf(angle:reduced ? 0 : sin(t * .pi)*0.33*cos(Float(drop.index)*2.4),axis:[0,0,1])
        actor.shadow.simdPosition = end+up*0.034
        actor.shadow.simdOrientation = frame*simd_quatf(angle:-.pi/2,axis:[1,0,0])
        actor.shadow.opacity = CGFloat(t*0.71)
        if settle >= 1 {
            drops.removeValue(forKey:id)
            actor.phase = 0
            actor.restUntil = phase+0.35
            finishBoardingIfReady()
        }
        return true
    }

    private func beginFenceHop(_ actor: Actor, from origin: TrailPoint?) {
        let landing = actor.position, level = game.pastureLevel
        let rail = TrailMap.ranchCenter.y-TrailMap.pastureSize(level).y
        guard landing.y < rail else { return }
        let origins = ([0,0.45,-0.45,0.9,-0.9] as [Float]).map { TrailPoint(landing.x+$0,rail+0.65) }
        guard let takeoff = origins.first(where: {
            abs($0.x-TrailMap.ranchCenter.x) > 1.3
                && map.inPasture($0,level:level,inset:0.37) && open($0)
        }) else { return }
        let approach = origin.map { start in
            TrailNavigation.leg(from:start,to:takeoff) { point in
                self.map.inPasture(point,level:level,inset:0.37) && self.open(point)
            }
        } ?? []
        actor.position = approach.isEmpty ? takeoff : origin ?? takeoff
        actor.fenceHop = FenceHop(approach:approach[...],takeoff:takeoff,landing:landing)
    }

    private func animateFenceHop(_ actor: Actor, dt: Float) {
        guard var hop = actor.fenceHop else { return }
        let reduced = UIAccessibility.isReduceMotionEnabled
        var lift: Float = 0, squash: Float = 0
        var direction = hop.landing-hop.takeoff
        if let step = hop.approach.first {
            direction = step-actor.position
            let distance = simd_length(direction), stride = dt*4.7
            if distance <= stride {
                actor.position = step
                hop.approach.removeFirst()
            } else {
                actor.position += direction*(stride/distance)
            }
            lift = reduced ? 0 : max(0,sin(phase*24))*0.20
        } else {
            let start = hop.airborneAt ?? phase
            hop.airborneAt = start
            let t = min(1,(phase-start)/0.61)
            let arc = 4*t*(1-t)
            actor.position = hop.takeoff+direction*t
            lift = arc*(reduced ? 0.61 : 1.28)
            squash = 0.14*sin(2 * .pi * t)
            if t >= 1 {
                actor.fenceHop = nil
                actor.restUntil = phase+0.28
                burst(at:position(of:hop.landing,lift:0.12),color:0xE5C795,power:0.58)
                play(.boop, at:hop.landing)
            }
        }
        if actor.fenceHop != nil { actor.fenceHop = hop }
        if simd_length_squared(direction) > 0.0001 { actor.yaw = atan2(direction.x,direction.y) }
        place(actor.node,at:actor.position,lift:lift,yaw:actor.yaw)
        actor.node.simdScale = SIMD3<Float>(1-squash,1+squash,1-squash)*0.70
        place(actor.shadow,at:actor.position,lift:0.034)
        actor.shadow.simdOrientation *= simd_quatf(angle:-.pi/2,axis:[1,0,0])
        actor.shadow.opacity = CGFloat(0.71-lift*0.30)
    }

    private func animateHatch(_ actor: Actor, since start: Float) {
        let t = min(1,(phase-start)/0.78)
        let bounce = sin(.pi*t)
        let lift: Float = UIAccessibility.isReduceMotionEnabled ? 0 : 0.45*bounce
        let size = 0.46*(0.24+0.76*t+0.34*bounce)
        place(actor.node,at:actor.position,lift:lift,yaw:actor.yaw)
        actor.node.simdScale = SIMD3<Float>(1+bounce*0.20,1-bounce*0.15,1+bounce*0.20)*size
        if t >= 1 { actor.hatchStart = nil; actor.restUntil = phase+0.36 }
    }

    private static let nestingHeart: SCNShape = {
        let path = UIBezierPath()
        path.move(to:.init(x:0,y:-0.37))
        path.addCurve(to:.init(x:-0.42,y:0.08),controlPoint1:.init(x:-0.12,y:-0.24),controlPoint2:.init(x:-0.42,y:-0.02))
        path.addCurve(to:.zero,controlPoint1:.init(x:-0.42,y:0.34),controlPoint2:.init(x:-0.15,y:0.38))
        path.addCurve(to:.init(x:0.42,y:0.08),controlPoint1:.init(x:0.15,y:0.38),controlPoint2:.init(x:0.42,y:0.34))
        path.addCurve(to:.init(x:0,y:-0.37),controlPoint1:.init(x:0.42,y:-0.02),controlPoint2:.init(x:0.12,y:-0.24))
        path.close()
        return SCNShape(path:path,extrusionDepth:0.02)
    }()

    private func nestingHearts(at point: TrailPoint) {
        let origin = SCNNode()
        place(origin,at:point,lift:1.03)
        inhabitants.addChildNode(origin)
        let reduced = UIAccessibility.isReduceMotionEnabled
        for i in 0..<3 {
            let offset = Float(i-1)
            let shape = Self.nestingHeart.copy() as! SCNShape
            let heart = art.node(shape,i == 1 ? 0xFF8EB5 : 0xFFC0CE,at:.init(offset*0.32,0,0),on:origin,glow:true)
            heart.constraints = [SCNBillboardConstraint()]
            heart.simdScale = .init(repeating:i == 1 ? 0.65 : 0.46)
            heart.opacity = 0
            heart.castsShadow = false
            heart.categoryBitMask = 2
            heart.runAction(.sequence([.wait(duration:0.12+Double(i)*0.21),.fadeIn(duration:0.15),
                                       .group([.moveBy(x:CGFloat(offset)*0.16,y:reduced ? 0 : 0.76,z:0,duration:0.90),
                                               .sequence([.wait(duration:0.44),.fadeOut(duration:0.46)])])]))
        }
        origin.runAction(.sequence([.wait(duration:1.65),.removeFromParentNode()]))
    }

    private func splatterMold(at point: TrailPoint, color: UInt32) {
        let splash = SCNNode()
        place(splash,at:point)
        inhabitants.addChildNode(splash)
        let reduced = UIAccessibility.isReduceMotionEnabled
        let puddle = art.oval(splash,color,0,0.032,0,0.48,0.042,0.35,gloss:true)
        puddle.castsShadow = false
        puddle.categoryBitMask = 2
        puddle.runAction(.sequence([.wait(duration:1.25),.fadeOut(duration:0.60)]))
        for i in 0..<(reduced ? 5 : 10) {
            let angle = Float(i)*2.39996
            let radius = (0.38+0.105*Float(i))*(reduced ? 0.58 : 1)
            let scale = 0.10+0.028*Float(i%4)
            let drop = art.oval(splash,color,0,0.30,0,scale,scale,scale,gloss:true)
            drop.castsShadow = false
            drop.categoryBitMask = 2
            let travel = SCNAction.customAction(duration:0.36) { node, elapsed in
                let t = min(1,Float(elapsed)/0.36)
                let arc = reduced ? 0 : sin(.pi*t)*0.61
                node.simdPosition = [cos(angle)*radius*t,0.035+0.30*(1-t)+arc,sin(angle)*radius*t]
                node.simdScale = [scale*(1+0.32*t),scale*(1-0.74*t),scale*(1+0.32*t)]
            }
            drop.runAction(.sequence([travel,.wait(duration:0.89),.fadeOut(duration:0.60)]))
        }
        splash.runAction(.sequence([.wait(duration:1.87),.removeFromParentNode()]))
    }

    private func beginMoldContact(_ first: Actor, _ second: Actor, fight: Bool, victim: UUID? = nil) {
        let toward = simd_normalize(second.position-first.position)
        first.contact = MoldContact(began:phase,toward:toward,fight:fight,
                                    defeated:first.creature.name == victim?.uuidString,showsImpact:true)
        second.contact = MoldContact(began:phase,toward:-toward,fight:fight,
                                     defeated:second.creature.name == victim?.uuidString,showsImpact:false)
        if !fight {
            let center = (first.position+second.position)/2
            nestingHearts(at:center)
            play(.boop, at:center)
        }
    }

    private func animateMoldContact(_ actor: Actor, _ contact: MoldContact) -> Bool {
        let reduced = UIAccessibility.isReduceMotionEnabled
        let duration: Float = contact.fight ? 1.18 : 1.65
        let t = min(1,(phase-contact.began)/duration)
        let crouch = sin(.pi*t)
        let pulse = contact.fight ? abs(sin(2.4 * .pi * t))*crouch : crouch
        let lunge = contact.fight ? sin(4 * .pi * t)*crouch : pulse*0.72
        let shift = actor.position+contact.toward*(lunge*(reduced ? 0.14 : 0.37))
        let lift: Float = reduced ? 0 : pulse*(contact.fight ? 0.40 : 0.11)
        let yaw = atan2(contact.toward.x,contact.toward.y)
        place(actor.node,at:moldOpen(actor,shift) ? shift : actor.position,lift:lift,yaw:yaw)
        actor.node.simdOrientation *= simd_quatf(angle:-pulse*(contact.fight ? 0.32 : 0.20),axis:[1,0,0])
        actor.node.simdScale = SIMD3<Float>(1+pulse*0.19,1-pulse*0.22,1+pulse*0.19)*0.70

        let beats = t >= 0.63 ? 2 : t >= 0.16 ? 1 : 0
        if contact.fight, contact.showsImpact, beats > contact.beats {
            actor.contact?.beats = beats
            let impact = SCNNode(geometry:Self.faerieGlimmer)
            impact.position = position(of:actor.position+contact.toward*0.4,lift:0.85)
            impact.constraints = [SCNBillboardConstraint()]
            impact.simdScale = .init(repeating:reduced ? 0.39 : 0.22)
            impact.categoryBitMask = 2
            impact.castsShadow = false
            inhabitants.addChildNode(impact)
            let grow = SCNAction.scale(to:0.48,duration:0.13)
            let fade = SCNAction.fadeOut(duration:0.24)
            impact.runAction(.sequence([reduced ? fade : .group([grow,fade]),.removeFromParentNode()]))
            play(.boop, at:actor.position)
        }
        guard t >= 1 else { return false }
        actor.contact = nil
        actor.restUntil = phase+0.38
        actor.yaw = yaw
        if contact.defeated {
            splatterMold(at:actor.position,color:actor.creature.kind.entry.color)
            play(.wormBurst, at:actor.position)
            game.reportScuffleLoss(actor.creature.kind)
        }
        return contact.defeated
    }

    private func animateMolds(dt frameDelta: Float) {
        var available: [Actor] = []
        var defeated: [Actor] = []
        let limited = UIAccessibility.isReduceMotionEnabled
        grazingElapsed += frameDelta
        let interval: Float = grazingCount >= 24 ? 1.0/30 : 0
        let grazingDelta = grazingElapsed + 0.0001 >= interval ? grazingElapsed : 0
        if grazingDelta > 0 { grazingElapsed = 0 }
        let now = game.now
        flapAngle += ((drops.isEmpty ? 0 : 1.12)-flapAngle)*min(1,frameDelta*14)
        keeper?.backpackFlap.eulerAngles.x = flapAngle
        for (id,actor) in actors {
            if !drops.isEmpty && drops[id] != nil && animateDrop(actor) { continue }
            if catchAction?.actor === actor { continue }
            if actor.fenceHop != nil { animateFenceHop(actor,dt:frameDelta); continue }
            if let start = actor.hatchStart { animateHatch(actor,since:start); continue }
            if let hop = actor.revealHop { animateReveal(actor,hop,reduced:limited); continue }
            if let contact = actor.contact {
                actor.settleMotion(at:phase,reduced:limited)
                if animateMoldContact(actor,contact) { defeated.append(actor) }
                continue
            }
            let dt: Float
            if case .resident = actor.creature, phase >= actor.dartUntil {
                guard grazingDelta > 0 else { continue }
                dt = grazingDelta
            } else {
                dt = frameDelta
            }
            let dist = simd_distance(actor.position,player)
            if !actor.revealed {
                actor.hidingPlace?.rustle(at:phase+actor.phase*2.6,nearby:dist<3.9,reduced:limited)
                continue
            }
            available.append(actor)
            if phase >= actor.nextTurn && phase >= actor.escapeUntil {
                actor.direction += .random(in:-1.6...1.6)
                actor.nextTurn = phase + .random(in:1.8...4.2)
            }
            let away = actor.position-actor.home, homeDistance = simd_length(away)
            if homeDistance > 5.15 { actor.returning = true }
            if homeDistance < 2.75 { actor.returning = false }
            var input = TrailPoint(sin(actor.direction),cos(actor.direction))
            var scare = false
            if phase >= actor.escapeUntil {
                if actor.returning && homeDistance > 0.01 { input = -away/homeDistance }
                else if case .wild = actor.creature, dist < 3.7 && dist > 0.18 {
                    input = (actor.position-player)/dist
                    scare = true
                }
            }
            if actor === hungryVisitor, let stop = feedingPath.first {
                let delta = stop-actor.position
                if simd_length(delta) < 0.22 { feedingPath.removeFirst() }
                else { input = simd_normalize(delta) }
            }
            let stride = actor.creature.kind.disposition.stride
            let darting = phase < actor.dartUntil, paused = phase < actor.restUntil && !darting
            let speed: Float = darting ? 4.8 : paused ? 0 : (scare ? 2.23 : 0.91)*stride
            let spring = actor.creature.kind == .slinky && !limited
            let lastPhase = actor.phase
            let step: TrailPoint
            if spring {
                let size = actor.size(at:now)
                let previous = SlinkyRig.distance(at:actor.phase)
                actor.phase += dt*speed*0.56/(SlinkyRig.stepLength*size)
                let travel = (SlinkyRig.distance(at:actor.phase)-previous)*size
                step = input*travel
            } else {
                actor.phase += dt*(scare ? 1.69 : 1.15)*stride
                let bounce = max(0,sin(actor.phase * .pi * 2))
                var pace = 0.27+bounce*0.91
                if actor.winged {
                    let flight = limited || paused ? 0 : max(MoldMotion.flight(at:phase+actor.motionOffset),darting || scare ? 0.74 : 0)
                    actor.flight += (flight-actor.flight)*min(1,dt*6.4)
                    if !limited { pace = actor.flight*0.86 }
                }
                step = input*(speed*pace*dt)
            }
            let next = actor.position+step
            let clear = step == .zero || moldOpen(actor,next)
            if clear { actor.position = next }
            else if spring { actor.phase = lastPhase }
            if !clear && simd_length_squared(step) > 0.000001 && phase-actor.impactAt > 0.5 {
                actor.impactAt = phase
                actor.impactNormal = input
                let heading = atan2(input.x,input.y)
                for angle: Float in [2.25,-2.25,.pi,1.35,-1.35,0.65,-0.65] {
                    let yaw = heading+angle, look = TrailPoint(sin(yaw),cos(yaw))
                    if moldOpen(actor,actor.position+look*0.17) && moldOpen(actor,actor.position+look*0.57) {
                        actor.direction = yaw
                        break
                    }
                }
                actor.escapeUntil = phase+1.12
                actor.nextTurn = max(actor.nextTurn,actor.escapeUntil+0.3)
            }
            actor.boop = max(0,actor.boop-dt*1.6)
            let target = spring ? atan2(input.x,input.y)-Float.pi/2 : 0.27+input.x*0.65
            var look = target
            if phase < actor.bondLookUntil {
                let toward = player-actor.position
                look = atan2(toward.x,toward.y)
            } else if let point = actor.nudgeTarget, phase < actor.restUntil {
                let toward = point-actor.position
                look = atan2(toward.x,toward.y)
            } else {
                actor.nudgeTarget = nil
            }
            let turn = look-actor.yaw
            actor.yaw += atan2(sin(turn),cos(turn))*min(1,dt*7)
        }
        if grazingDelta > 0 { separateMolds(available,dt:grazingDelta) }
        for actor in available {
            if actor.contact != nil { continue }
            let age = phase+actor.motionOffset
            let size = actor.size(at:now)
            let (jump, rhythm) = MoldMotion.bodyPose(kind: actor.creature.kind, winged: actor.winged, time: age,
                                                    step: actor.phase, flight: actor.flight, size: size,
                                                    darting: phase < actor.dartUntil, reduced: limited)
            actor.motion?.pose(at:age,step:actor.phase,flight:actor.flight,resting:false,reduced:limited)
            let t = min(1,max(0,(phase-actor.impactAt)/0.34))
            let impact = sin(.pi*sqrt(t))*(limited ? 0.14 : 0.31)
            let normal = actor.impactNormal
            let lateral = abs(normal.x*cos(actor.yaw)-normal.y*sin(actor.yaw))
            actor.node.simdScale = size*SIMD3(1+rhythm+impact*(0.25-1.25*lateral),
                                             1-rhythm+impact*0.55,1+rhythm+impact*(lateral-0.85))
            let frame = PlanetSurface.frame(actor.position)
            let up = frame.act(SIMD3<Float>(0,1,0)), radius = PlanetSurface.radius+ground(actor.position)
            actor.node.simdPosition = up*(radius+jump+actor.boop)
            actor.node.simdOrientation = frame*simd_quatf(angle:actor.yaw,axis:[0,1,0])
            actor.shadow.simdPosition = up*(radius+0.034)
            actor.shadow.simdOrientation = frame*simd_quatf(angle:-.pi/2,axis:[1,0,0])
            actor.shadow.opacity = CGFloat(0.71-jump*0.35)
        }
        for actor in defeated {
            actors.removeValue(forKey:actor.creature.name)
            actor.node.removeFromParentNode()
            actor.shadow.removeFromParentNode()
            actor.hidingPlace?.discard()
        }
    }

    private func separateMolds(_ available: [Actor], dt: Float) {
        var buckets: [SIMD2<Int32>: [Actor]] = [:]
        for actor in available {
            if actor.contact != nil { continue }
            let at = actor.position / 1.55
            let grid = SIMD2<Int32>(Int32(floor(at.x)), Int32(floor(at.y)))
            for x in -1...1 {
                for z in -1...1 {
                    for other in buckets[grid &+ [Int32(x),Int32(z)],default:[]] {
                        if other.contact != nil || actor.contact != nil { continue }
                        let gap = actor.position-other.position
                        let squared = simd_length_squared(gap)
                        guard squared < 1, squared > 0.002*0.002 else { continue }
                        let distance = sqrt(squared)
                        let separation = (gap/distance) * min(dt*1.55,(1-distance)*0.24)
                        if moldOpen(actor,actor.position+separation) { actor.position += separation }
                        if moldOpen(other,other.position-separation) { other.position -= separation }
                        if phase > nextBump,
                           case .resident(let first) = actor.creature, case .resident(let second) = other.creature {
                            nextBump = phase + 0.65
                            actor.boop = 0.18
                            other.boop = 0.22
                            if game.bump(first,second) != nil {
                                beginMoldContact(actor,other,fight:false)
                            } else if let fight = game.scuffle(first,second) {
                                let victim: UUID? = if case .exploded(let id) = fight { id } else { nil }
                                beginMoldContact(actor,other,fight:true,victim:victim)
                            }
                        }
                    }
                }
            }
            buckets[grid,default:[]].append(actor)
        }
    }

    private func animateWorms(dt: Float) {
        var claimedPrey = Set<String>()
        var preyByArea = [Int:[Actor]]()
        for enemy in Array(enemies.values) {
            if controls.fainting { return }
            if enemy.meal != nil { animateSwallow(enemy); continue }
            let rise = min(1, max(0, 1 + (phase - enemy.risesAt) / Enemy.riseDuration))
            if rise < 1 {
                let air = max(0,(rise-0.16)/0.84)
                let uncover = min(1,rise/0.26)
                let arch = 4*air*(1-air)
                let reduced = UIAccessibility.isReduceMotionEnabled
                let scale = enemy.worm.size.scale
                let lift = scale * ((uncover-1)*1.45 + arch*(reduced ? 0.34 : 1.32))
                enemy.position = enemy.burrow + (enemy.landing-enemy.burrow)*air
                place(enemy.node,at:enemy.position,lift:lift,yaw:enemy.angle)
                let pitch = reduced ? 0 : sin(2 * .pi * air)*0.78
                enemy.node.simdOrientation *= simd_quatf(angle:-pitch,axis:[1,0,0])
                enemy.model.head.eulerAngles.x = -0.23*arch
                for (i,segment) in enemy.model.segments.enumerated() {
                    segment.position.y = arch*Float(i)*0.078
                }
                continue
            }
            if !enemy.landed {
                enemy.landed = true
                enemy.position = enemy.landing
                if !UIAccessibility.isReduceMotionEnabled {
                    burst(at:position(of:enemy.position),color:game.state.habitat.palette.path,
                          power:enemy.worm.size.scale*0.42)
                }
            }
            let local = map.area(at:enemy.position).id
            let previous = enemy.position
            if attackKeeper(enemy) { continue }
            let level = game.pastureLevel
            let inPasture = map.inPasture(enemy.position,level:level)
            if preyByArea[local] == nil { preyByArea[local] = wormPrey(in: local) }
            let food = preyByArea[local, default: []].filter { map.inPasture($0.position,level:level) == inPasture }
            let unclaimed = food.filter { !claimedPrey.contains($0.creature.name) }
            if let target = (unclaimed.isEmpty ? food : unclaimed).min(by: { simd_distance_squared($0.position,enemy.position) < simd_distance_squared($1.position,enemy.position) }) {
                claimedPrey.insert(target.creature.name)
                let difference = target.position-enemy.position
                let distance = simd_length(difference)
                let range = enemy.worm.size.scale * 0.76
                if distance > 0.07 { enemy.angle = atan2(difference.x,difference.y) }
                if distance > range && phase >= enemy.chewsUntil,
                   let goal = chase(from: enemy.position, delta: difference / distance * dt * enemy.worm.pursuitSpeed) {
                    enemy.position = goal
                }
                if distance <= range && game.now >= enemy.worm.nextBite {
                    if !target.revealed, let cover = target.hidingPlace {
                        reveal(target, from: cover)
                        preyByArea[local] = nil
                        enemy.chewsUntil = phase + 0.85
                        continue
                    }
                    guard phase >= enemy.chewsUntil else { continue }
                    let ate: Bool
                    switch target.creature {
                    case .wild(let nest): ate = game.feedWorm(enemy.worm.id, nest: nest)
                    case .resident(let mold): ate = game.feedWorm(enemy.worm.id, resident: mold.id)
                    }
                    if ate {
                        beginSwallow(target,by:enemy)
                        preyByArea[local] = nil
                        continue
                    }
                }
            } else if phase >= enemy.chewsUntil {
                enemy.angle += dt * 0.74
                let stroll = TrailPoint(sin(enemy.angle),cos(enemy.angle)) * dt * 0.73
                if let goal = chase(from:enemy.position,delta:stroll), map.area(at:goal).id == local {
                    enemy.position = goal
                } else {
                    enemy.angle += dt * 3.7
                }
            }
            enemy.hit = max(0,enemy.hit-dt*2.2)
            enemy.stride += simd_distance(previous,enemy.position) * 6.3
            let reduced = UIAccessibility.isReduceMotionEnabled
            let sway: Float = reduced ? 0 : sin(enemy.stride)
            let chew = max(0, (enemy.chewsUntil - phase) / 0.42)
            let snap = chew * abs(sin(chew * 9.0))
            for (index, segment) in enemy.model.segments.enumerated() {
                let wave: Float = reduced ? 0 : sin(enemy.stride - Float(index) * 0.76)
                segment.position.x = wave * (0.16 - Float(index) * 0.024)
                segment.position.y = abs(wave) * 0.065
            }
            enemy.model.head.position.y = 0.77 + abs(sway) * 0.09
            enemy.model.head.position.z = 0.37
            enemy.model.head.eulerAngles.x = snap * 0.33 - enemy.hit * 0.45
            enemy.model.mouth.scale.y = 0.57 + snap * 0.95
            enemy.node.position = position(of:enemy.position)
            enemy.node.simdOrientation = PlanetSurface.frame(enemy.position)*simd_quatf(angle:enemy.angle,axis:[0,1,0])
        }
    }

    private func beginSwallow(_ actor: Actor, by enemy: Enemy) {
        place(enemy.node,at:enemy.position,yaw:enemy.angle)
        let prey = actor.node, world = prey.simdWorldTransform
        actors.removeValue(forKey:actor.creature.name)
        actor.shadow.removeFromParentNode()
        actor.hidingPlace?.discard()
        enemy.node.addChildNode(prey)
        prey.simdWorldTransform = world
        let resident = if case .resident = actor.creature { true } else { false }
        enemy.meal = Swallow(prey:prey,resident:resident,origin:prey.simdPosition,scale:prey.simdScale,start:phase,
                             full:!game.activeWorms.contains { $0.id == enemy.worm.id })
        sync()
    }

    private func animateSwallow(_ enemy: Enemy) {
        guard var meal = enemy.meal else { return }
        let age = (phase-meal.start)*1.25
        let open = min(1,age/0.22)
        let bite = min(1,max(0,(age-0.22)/0.27))
        let draw = bite*bite*(3-2*bite)
        let mouth = enemy.model.mouth, head = enemy.model.head
        head.eulerAngles.x = -0.34*open*(1-draw)+0.19*sin(draw * .pi)
        head.position.z = 0.37 + 0.25*sin(draw * .pi)
        mouth.scale.y = 0.7 + 1.85*open*(1-draw)
        mouth.scale.x = 1+0.23*open*(1-draw)
        let throat = mouth.simdConvertPosition([0,-0.05,-0.10],to:enemy.node)
        let arc: Float = UIAccessibility.isReduceMotionEnabled ? 0.04 : 0.33
        meal.prey.simdPosition = meal.origin+(throat-meal.origin)*draw + [0,arc*sin(draw * .pi),0]
        meal.prey.simdScale = meal.scale*(1-0.98*draw)*[1+0.22*sin(draw * .pi),1-0.30*sin(draw * .pi),1]
        if age >= 0.28, !meal.bit { meal.bit = true; play(.chomp, at:enemy.position) }
        if age >= 0.49, !meal.gulped {
            meal.gulped = true
            meal.prey.removeFromParentNode()
            play(.gulp, at:enemy.position)
        }
        let segments = enemy.model.segments
        for (index,part) in segments.enumerated() {
            let arrival = 0.53+0.095*Float(segments.count-1-index)
            let t = min(1,max(0,(age-arrival)/0.23))
            let bulge = sin(.pi*t)*0.33
            part.simdScale = [1+bulge,1+bulge,1]
        }
        enemy.meal = meal
        if age >= 1.10 {
            enemy.meal = nil
            mouth.simdScale = [1,0.72,1]
            head.eulerAngles.x = 0
            head.position.z = 0.37
            if meal.full { removeEnemy(enemy.worm.id,burrowing:true) }
            else {
                let size = CGFloat(enemy.worm.size.scale)*(1+CGFloat(enemy.worm.meals)*0.09)
                enemy.node.runAction(.scale(to:size,duration:0.22),forKey:"fed")
            }
        }
    }

    private func flashKeeper() {
        guard let keeper else { return }
        if hurtGeometry.isEmpty {
            let tint = art.material(UIAccessibility.isReduceMotionEnabled ? 0xB4565F : 0xF05058,glow:true)
            keeper.pelvis.enumerateChildNodes { node,_ in
                guard let normal = node.geometry, let red = normal.copy() as? SCNGeometry else { return }
                red.materials = Array(repeating:tint,count:max(1,normal.materials.count))
                self.hurtGeometry.append((node,normal,red))
            }
        }
        for part in hurtGeometry { part.node.geometry = part.red }
        hurtUntil = phase+0.25
        feedback.impactOccurred(intensity:0.9)
    }

    private func faintKeeper() {
        RanchSound.shared.play(.keeperFaint)
        closeSentry()
        clearCatch()
        zapperAction = nil
        clickTarget = nil
        waypoints.removeAll()
        velocity = .zero
        motion = .zero
        faintedAt = phase
        wokeAtRanch = false
        controls.fainting = true
    }

    private func recoverKeeper(age: Float) {
        if age >= 0.21 && !wokeAtRanch { controls.blackout = true }
        if age >= 0.66 && !wokeAtRanch {
            wokeAtRanch = true
            for enemy in enemies.values { enemy.node.removeFromParentNode() }
            enemies.removeAll()
            player = map.start
            gait = KeeperGait()
            hopTime = 1
            takeoffHeight = nil
            lastStone = nil
            focus = cameraFocus
            cameraState = nil
            sync()
            moveKeeper(dt:1/60)
        }
        if age >= 0.84 { controls.blackout = false }
        if age >= 1.22 {
            controls.fainting = false
            faintedAt = nil
        }
    }

    private func attackKeeper(_ enemy: Enemy) -> Bool {
        let metric = PlanetSurface.metric(at:enemy.position,height:ground(enemy.position))
        let delta = (player-enemy.position)*metric, distance = simd_length(delta)
        let inReach = distance <= enemy.worm.size.keeperBiteReach
            && !map.onRiftCrown(player)
            && !map.inPasture(player,level:game.pastureLevel)
            && map.area(at:player).id == map.area(at:enemy.position).id
            && TrailNavigation.isClear(from:enemy.position,to:player) { open($0) }
        let strike: Float
        if let pending = enemy.strikeAt {
            strike = pending
        } else {
            guard inReach, phase >= enemy.chewsUntil, game.now >= enemy.worm.nextBite else { return false }
            strike = phase + Enemy.biteWindup
            enemy.strikeAt = strike
        }

        if inReach, distance > 0.04 { enemy.angle = atan2(delta.x,delta.y) }
        let t = min(1,max(0,1-(strike-phase)/Enemy.biteWindup))
        enemy.model.head.position.y = 0.77+0.38*t
        enemy.model.head.position.z = 0.37-0.17*t
        enemy.model.head.eulerAngles.x = -0.53*t
        enemy.model.mouth.scale.y = 0.78+1.82*t
        if phase >= strike {
            enemy.strikeAt = nil
            enemy.chewsUntil = phase+0.8
            if inReach {
                let hit = game.biteKeeper(enemy.worm.id)
                if hit != .missed {
                    enemy.model.mouth.scale.y = 0.28
                    enemy.model.head.eulerAngles.x = 0.20
                    enemy.model.head.position.z = 0.70
                    enemy.model.head.position.y = 0.90
                    play(.chomp, at:enemy.position)
                    flashKeeper()
                    if hit == .fainted { faintKeeper(); return true }
                }
            }
        }
        place(enemy.node,at:enemy.position,yaw:enemy.angle)
        return true
    }

    private func chase(from point: TrailPoint, delta: TrailPoint) -> TrailPoint? {
        let cross = TrailPoint(delta.y, -delta.x)
        for direction in [delta, cross, -cross] {
            let next = advance(from: point, delta: direction)
            if next != point, !map.onRiftCrown(next) { return next }
        }
        return point
    }

    private func fireSentries(dt: Float) {
        guard !enemies.isEmpty else { return }
        for (id,defense) in defenses {
            var closest: Enemy?
            var nearest = defense.pylon.radius * defense.pylon.radius
            for enemy in enemies.values where phase >= enemy.targetableAt && enemy.meal?.full != true {
                let distance = simd_distance_squared(enemy.position,defense.pylon.point)
                if distance <= nearest { closest = enemy; nearest = distance }
            }
            guard let enemy = closest, defense.model.track(wormImpact(enemy),dt:dt), phase >= defense.nextShot else { continue }
            defenses[id]?.nextShot = phase + Float(defense.pylon.cooldown)
            zap(enemy,from:defense.model.muzzle.worldPosition,damage:defense.pylon.damage,tint:0x7DEDD8)
        }
    }

    private func updateContext() {
        let percent = Int((Self.defaultZoom / zoom * 100).rounded())
        if controls.zoomPercent != percent { controls.zoomPercent = percent }
        if case .place = controls.sentryInteraction { updatePlacement() }
        updateRabbitMarker()
        let atDoor = targetIsClose(.hideaway)
        stirEntranceOnApproach()
        if controls.atSecretDoor != atDoor { controls.atSecretDoor = atDoor }
        let region = map.inPasture(player,level:game.pastureLevel) ? map.ranchName : map.area(at:player).name
        if controls.area != region {
            Task { @MainActor [weak self] in
                self?.controls.area = region
            }
        }
        if let clickTarget {
            if targetIsClose(clickTarget) {
                self.clickTarget = nil
                waypoints = []
                perform(clickTarget)
            } else if let point = worldPoint(for:clickTarget), phase >= nextPursuit, waypoints.count <= 1 {
                nextPursuit = phase + 0.16
                waypoints = travelPath(to:point)
            } else if worldPoint(for:clickTarget) == nil {
                self.clickTarget = nil
            }
        }
    }

    private var firstStepPoint: TrailPoint { TrailMap.ranchCenter + [0,-4.3] }

    private func rabbitTarget(_ step: RabbitStep) -> Target? {
        if let building = step.careBuilding { return .care(building) }
        if step == .nursery { return .nursery }
        guard step == .find || step == .findParent else { return nil }
        let parent = step == .findParent ? game.missingStarterParent : nil
        let candidates = actors.values.filter { actor in
            guard case .wild(let nest) = actor.creature, actor.revealed, actor.revealHop == nil,
                  game.isAvailable(nest) else { return false }
            return parent == nil || nest.kind == parent
        }
        let nearer: (Actor, Actor) -> Bool = {
            simd_distance_squared($0.position,self.player) < simd_distance_squared($1.position,self.player)
        }
        let candidate = candidates.filter(pipMoldIsOnScreen).min(by:nearer) ?? candidates.min(by:nearer)
        return candidate.map { .mold($0.creature.name) }
    }

    private func pipMoldIsOnScreen(_ actor: Actor) -> Bool {
        let world = position(of:actor.position,lift:0.8)
        let location = SIMD3<Float>(world)
        guard simd_dot(location,cameraRig.simdPosition-location) > 0 else { return false }
        let point = projectPoint(world)
        let playArea = CGRect(x:12,y:bounds.height*0.16,width:max(0,bounds.width-24),height:bounds.height*0.58)
        return (0..<1).contains(point.z) && playArea.contains(CGPoint(x:CGFloat(point.x),y:CGFloat(point.y)))
    }

    private func updateRabbitMarker() {
        let point: TrailPoint?
        if game.learningRanch, let step = game.rabbitStep {
            if step == .walk, simd_distance(player,map.start) > 1.9 { game.walkedWithRabbit() }
            let currentStep = game.rabbitStep ?? step
            if currentStep == .walk {
                point = firstStepPoint
            } else if let target = rabbitTarget(currentStep) {
                if case .mold(let id) = target, let actor = actors[id], !pipMoldIsOnScreen(actor) { point = nil }
                else { point = worldPoint(for:target) }
            } else {
                point = nil
            }
        } else if game.canShowRabbitTip(.ship), game.readyDestination != nil {
            point = map.dock
        } else {
            rabbitMarker?.removeFromParentNode(); rabbitMarker = nil
            return
        }
        guard let point else { rabbitMarker?.isHidden = true; return }
        let marker: SCNNode
        if let cached = rabbitMarker { marker = cached } else {
            marker = SCNNode()
            let ring = art.hoop(marker,0xFFD36D,0.68,0.045,0,0.07,0,glow:true)
            ring.scale.z = 0.88
            let cone = SCNCone(topRadius:0,bottomRadius:0.25,height:0.46)
            let gold = SCNMaterial()
            gold.lightingModel = .constant
            gold.diffuse.contents = pigment(0xFFE69A)
            gold.readsFromDepthBuffer = false
            gold.writesToDepthBuffer = false
            cone.firstMaterial = gold
            let arrow = SCNNode(geometry:cone)
            arrow.position = .init(0,1.85,0)
            arrow.eulerAngles.z = .pi
            arrow.renderingOrder = 10
            marker.addChildNode(arrow)
            if !UIAccessibility.isReduceMotionEnabled {
                let bob = SCNAction.moveBy(x:0,y:0.18,z:0,duration:0.55)
                arrow.runAction(.repeatForever(.sequence([bob,bob.reversed()])))
            }
            marker.enumerateChildNodes { n,_ in n.categoryBitMask = 2; n.castsShadow = false }
            inhabitants.addChildNode(marker)
            rabbitMarker = marker
        }
        marker.isHidden = false
        place(marker,at:point)
    }

    func followPip() {
        if game.rabbitStep == .walk {
            clickTarget = nil; waypoints = travelPath(to:firstStepPoint)
        } else if let step = game.rabbitStep, let target = rabbitTarget(step) {
            pursue(target)
        } else if game.rabbitTip == .ship { pursue(.ship) }
    }

    func engageWorm() {
        guard controls.sentryInteraction == nil, !controls.fainting, flight == nil,
              let target = enemies.values.filter({ $0.meal?.full != true })
                .min(by: { simd_distance_squared($0.position, player) < simd_distance_squared($1.position, player) })
        else { return }
        pursue(.worm(target.worm.id))
    }

    private func nearestTarget() -> Target? {
        if let enemy = enemies.values.filter({ targetIsClose(.worm($0.worm.id)) })
            .min(by:{ simd_distance($0.position,player) < simd_distance($1.position,player) }) { return .worm(enemy.worm.id) }
        let animals = actors.values.compactMap { actor -> (Target,Float)? in
            guard actor.revealHop == nil else { return nil }
            let distance = simd_distance(actor.position,player)
            return distance <= 1.96 ? (.mold(actor.creature.name),distance) : nil
        }
        let objects = map.crossings.filter { map.areas[$0.area].cost > 0 && !game.expedition.gates.contains(map.gateID($0.area)) }.map { Target.gate($0.area) }
            + map.markers.map { Target.note($0.id) } + [.riftPortal,.nursery,.faerie,.ship,.hideaway] + RanchBuilding.allCases.map(Target.care)
        var all = animals
        for index in 0..<RiftJourney.guardianCount where sanctuary != nil {
            let target: Target = game.riftJourney.released.contains(index) ? .guardian(index) : .crystalPrison(index)
            if targetIsClose(target), let point = worldPoint(for: target) {
                all.append((target, simd_distance(player, point)))
            }
        }
        for (id,defense) in defenses where targetIsClose(.sentry(id)) { all.append((.sentry(id),simd_distance(player,defense.pylon.point))) }
        all += objects.compactMap { target -> (Target,Float)? in
            guard targetIsClose(target), let point = worldPoint(for:target) else { return nil }
            return (target,simd_distance(point,player))
        }
        if let closest = all.min(by: { $0.1 < $1.1 }) { return closest.0 }
        guard map.site != .ranch else { return nil }
        let visible = actors.values.filter { $0.revealed && $0.revealHop == nil && simd_distance($0.position,player) <= 4.3 }
        return visible.min { simd_distance($0.position,player) < simd_distance($1.position,player) }
            .map { .mold($0.creature.name) }
    }

    private func targetIsClose(_ target: Target) -> Bool {
        guard let center = worldPoint(for:target) else { return false }
        let distance = simd_distance(center,player)
        switch target {
        case .hideaway: return true
        case .worm: return distance <= game.zapRange
        case .gate: return distance <= 2.48
        case .riftPortal, .crystalPrison, .guardian:
            return simd_length((center - player) * PlanetSurface.metric(at: player, height: ground(player))) <= 2.1
        default: return distance <= 1.96
        }
    }

    private func worldPoint(for target: Target) -> TrailPoint? {
        switch target {
        case .mold(let id):
            guard let actor = actors[id], drops[id] == nil, actor.fenceHop == nil,
                  actor.contact == nil, actor.revealHop == nil else { return nil }
            return actor.position
        case .worm(let id): return enemies[id]?.meal?.full == true ? nil : enemies[id]?.position
        case .gate(let id):
            return game.expedition.gates.contains(map.gateID(id)) ? nil : map.crossings.first(where: { $0.area == id })?.gate
        case .note(let id):
            return game.canReadTrailNotes ? map.markers.first { $0.id == id && openAreas.contains($0.area) }?.at : nil
        case .riftPortal:
            return sanctuary != nil && game.atRiftSummit ? map.riftPortal : nil
        case .crystalPrison(let index):
            guard sanctuary != nil, game.atRiftSummit, !game.riftJourney.released.contains(index) else { return nil }
            return map.guardianPrison(index)
        case .guardian(let index):
            guard game.atRiftSummit, game.riftJourney.released.contains(index) else { return nil }
            return sanctuary?.position(of: index)
        case .care(let building): return buildingLots[building]?.entrance
        case .nursery: return TrailMap.nurseryLot.entrance
        case .faerie: return faerie == nil ? nil : faeriePoint
        case .sentry(let id): return defenses[id]?.pylon.point
        case .hideaway:
            guard let entry = hideawayEntrance, openAreas.contains(entry.area), entry.canEnter(from: player),
                  TrailNavigation.isClear(from: player, to: entry.point, open: { self.open($0) }) else { return nil }
            return entry.point
        case .crowdedGate: return crowdSign == nil ? nil : frontGate
        case .ship: return map.dock
        }
    }

    func interact() {
        if let target = nearestTarget() { pursue(target) }
    }

    func deploy() {
        guard flight == nil, game.upgrade(.sentry)>0 else { return }
        beginPlacement(packed:game.expedition.packedSentries?.first)
    }

    private func beginPlacement(packed id: UUID?) {
        closeSentry()
        clickTarget = nil
        waypoints.removeAll()
        controls.sentryInteraction = .place(packed:id)
        let ghost = SentryModel(art:art,level:game.upgrade(.sentry)).root
        ghost.opacity = 0.56
        footprint = art.hoop(ghost,0x9CFFD5,0.82,0.055,0,0.07,0,glow:true)
        ghost.enumerateChildNodes { node,_ in node.categoryBitMask = 2; node.castsShadow = false }
        inhabitants.addChildNode(ghost)
        preview = ghost
        let ahead = player + TrailPoint(sin(facing),cos(facing))*1.6/PlanetSurface.metric(at:player,height:ground(player))
        placementPoint = open(ahead,clearance:0.65) ? ahead : player
        updatePlacement()
    }

    private func updatePlacement() {
        guard case .place(let id) = controls.sentryInteraction, let preview else { return }
        let issue: String?
        if let point = placementPoint {
            place(preview,at:point)
            preview.isHidden = false
            issue = open(point,clearance:0.65) ? game.placementIssue(at:point,in:map,packed:id) : String(localized: "Choose clear ground.")
        } else {
            preview.isHidden = true
            issue = String(localized: "Choose clear ground.")
        }
        if controls.placementIssue != issue {
            controls.placementIssue = issue
            footprint?.geometry?.firstMaterial = art.material(issue == nil ? 0x9CFFD5 : 0xFF816E,glow:true)
        }
    }

    func confirmPlacement() {
        guard case .place(let id) = controls.sentryInteraction else { return }
        updatePlacement()
        guard controls.placementIssue == nil, let point = placementPoint,
              game.deployPylon(at:point,in:map,packed:id) else { return }
        closeSentry()
        sync()
        play(.confirm, at:point)
    }

    func pickUpSentry() {
        guard case .inspect(let id) = controls.sentryInteraction, targetIsClose(.sentry(id)),
              game.packSentry(id) else { closeSentry(); return }
        sync()
        beginPlacement(packed:id)
    }

    func closeSentry() {
        preview?.removeFromParentNode()
        preview = nil
        footprint = nil
        placementPoint = nil
        if controls.sentryInteraction != nil { controls.sentryInteraction = nil }
        if controls.placementIssue != nil { controls.placementIssue = nil }
    }

    func fireDeathRay() {
        let targets = game.activeWorms.map(\.id)
        game.fireDeathRay()
        if game.activeWorms.isEmpty {
            for id in targets { removeEnemy(id,burrowing:false) }
        }
        sync()
    }

    func confirmGate(_ offer: TrailGateOffer) {
        guard map.site == offer.site, let crossing = map.crossings.first(where:{ $0.area == offer.area }),
              targetIsClose(.gate(offer.area)), map.areas[offer.area].cost == offer.cost else { return }
        game.unlock(crossing,in:map)
        if game.expedition.gates.contains(offer.id) {
            burst(at:position(of:crossing.gate,lift:0.68),color:0xFFE0AD,power:1.35)
            play(.confirm, at:crossing.gate)
            sync()
        }
    }

    func walkHome() {
        guard flight == nil else { return }
        motion = .zero
        clickTarget = nil
        waypoints = travelPath(to:map.start)
    }

    func visitTrough() { pursue(.care(.trough)) }
    func visitNursery() { pursue(.nursery) }

    func walkToShip() {
        guard isActive, flight == nil, !controls.fainting else { return }
        pursue(.ship)
    }

    func launch(to habitat: Habitat) -> Bool {
        guard flight == nil, drops.isEmpty, game.netCount == 0, targetIsClose(.ship), map.inPasture(player,level:game.pastureLevel),
              habitat != game.state.habitat else { return false }
        game.travel(to:habitat)
        sync()
        guard game.state.habitat == habitat else { return false }
        if flight == nil { play(.rocketLanding, at:map.dock) }
        return true
    }

    func enterHideaway() {
        guard isActive, targetIsClose(.hideaway) else { return }
        perform(.hideaway)
    }

    func stepForward() {
        motion = .zero
        waypoints = [player - compassDown * 3.0]
    }

    private func perform(_ target: Target) {
        guard catchAction == nil, targetIsClose(target) else { return }
        let point = worldPoint(for: target)
        if let point, simd_distance(point,player) > 0.1 {
            let d = (point-player)*PlanetSurface.metric(at:player,height:ground(player))
            facing = atan2(d.x,d.y)
        }
        switch target {
        case .mold(let id):
            guard let actor = actors[id] else { return }
            perform(on:actor)
        case .worm(let id):
            guard let enemy = enemies[id], phase >= nextZap else { return }
            if phase < enemy.targetableAt {
                clickTarget = target
                waypoints.removeAll()
                return
            }
            nextZap = phase + 0.23
            clickTarget = nil
            waypoints.removeAll()
            let ready = zapperAction.map { $0.fired && phase - $0.startedAt < 0.32 } ?? false
            zapperAction = ZapperAction(target:id,startedAt:ready ? phase-0.087 : phase)
        case .gate(let id):
            let area = map.areas[id]
            controls.gateOffer = TrailGateOffer(site:map.site,area:id,name:area.name,cost:area.cost)
        case .note(let id):
            guard let marker = map.markers.first(where:{ $0.id == id }) else { return }
            controls.noteReward = game.read(marker)
            controls.note = marker
            play(.lore, at:marker.at)
        case .riftPortal: controls.riftOffer = .portal
        case .crystalPrison(let index): controls.riftOffer = .prison(index)
        case .guardian(let index):
            sanctuary?.glitch(index, at: phase)
        case .crowdedGate:
            controls.careRow = "pasture"
            onOpenPanel(.care)
        case .care(let building):
            if game.farm.level(building) > 0, building == .plot { controls.careRow = "sow" }
            else if game.farm.level(building) > 0, building == .trough { controls.careRow = "feed" }
            else { controls.careRow = building.rawValue }
            onOpenPanel(.care)
        case .nursery:
            controls.nurseryRecipe = game.unseenPairings.first
            onOpenPanel(.nursery)
        case .hideaway:
            if game.enterSecret(game.state.habitat) {
                motion = .zero; velocity = .zero; clickTarget = nil; waypoints.removeAll()
                controls.hideaway = game.state.habitat
                RanchSound.shared.play(.lore)
            }
        case .sentry(let id): controls.sentryInteraction = .inspect(id)
        case .ship:
            if map.inPasture(player,level:game.pastureLevel) {
                unpackCatch()
                boardAfterUnpacking = true
            }
        case .faerie:
            collectFaerie()
        }
        sync()
    }

    private func checkRiftThreshold(from previous: TrailPoint) {
        guard controls.riftOffer == nil, game.riftJourney.passage != .seeking,
              clickTarget == nil, let portal = worldPoint(for: .riftPortal) else { return }
        let metric = PlanetSurface.metric(at: portal, height: ground(portal))
        if simd_length((player - portal) * metric) < 0.92,
           simd_length((previous - portal) * metric) >= 0.92 {
            motion = .zero
            velocity = .zero
            waypoints.removeAll()
            controls.riftOffer = .portal
        }
    }

    func releaseGuardian(_ index: Int) {
        guard sanctuary != nil, targetIsClose(.crystalPrison(index)), game.canFreeGuardian(index) else { return }
        controls.riftCinematic = true
        guard game.freeGuardian(index) else { controls.riftCinematic = false; return }
        riftRelease = (index, phase, 0, cameraRig.simdPosition)
        motion = .zero
        velocity = .zero
        waypoints.removeAll()
        clickTarget = nil
        crystalHaptics.prepare()
        RanchSound.shared.play(.lore)
        updatePlayback()
    }

    private func animateCrystalRelease() {
        guard var release = riftRelease, let sanctuary else { return }
        let reduced = UIAccessibility.isReduceMotionEnabled
        let age = phase - release.time
        let point = map.guardianPrison(release.index)
        let height = ground(point)
        let frame = PlanetSurface.frame(map.riftPortal)
        let center = PlanetSurface.point(point, height)
        let fracture: Float = reduced ? 0.68 : 1.73
        keeper?.root.opacity = CGFloat(1 - min(1, age * 3.4))
        if !reduced {
            let cameraPose = center + frame.act([0, 4.15, 6.20])
            let pan = min(1, age * 1.02)
            cameraRig.simdPosition = release.camera + (cameraPose - release.camera) * pan * pan * (3 - 2 * pan)
            cameraRig.simdLook(at: center + frame.act([0, 1.45, 0]), up: frame.act([0, 1, 0]), localFront: [0, 0, -1])
            cameraState = nil
        }
        if age < fracture {
            let charge = age / fracture
            sanctuary.glow(release.index, strength: charge * charge * (0.86 + 0.14 * sin(age * 27)))
            let beat = Int(pow(charge, 1.8) * 6)
            if beat > release.step {
                crystalHaptics.impactOccurred(intensity: CGFloat(0.15 + charge * 0.59))
                crystalHaptics.prepare()
                release.step = beat
                riftRelease = release
            }
        } else if release.step < 7 {
            release.step = 7
            riftRelease = release
            sanctuary.release(release.index, at: phase, reduced: reduced)
            crystalHaptics.impactOccurred(intensity: 1)
            RanchSound.shared.play(.wormBurst)
        }
        if age >= fracture + (reduced ? 1.8 : 3.35) {
            riftRelease = nil
            controls.riftCinematic = false
            keeper?.root.opacity = 1
            cameraState = nil
            setCamera(at: focus)
            updatePlayback()
        }
    }

    private func collectFaerie() {
        guard let faerie, let spores = game.captureFaerie() else { return }
        let at = faerie.presentation.worldPosition
        faerieSparks(at:at)
        if let pod = game.state.pendingFaeriePod, !UIAccessibility.isReduceMotionEnabled {
            dropFaeriePod(pod.id, from:at)
        }
        pop(String(localized: "+\(amount(spores)) spores"),over:at,color:0xFFE197)
        play(.catchMold, at:faeriePoint)
        sync()
    }

    private static let closedPod = FaeriePodModel().root.flattenedClone()

    private func dropFaeriePod(_ id: UUID, from start: SCNVector3) {
        controls.fallingPod = id
        let shell = Self.closedPod.clone()
        shell.simdScale = .init(repeating:0.33)
        place(shell,at:faeriePoint,lift:0.34)
        let ground = shell.position
        shell.position = start
        inhabitants.addChildNode(shell)
        let fall = SCNAction.move(to:ground,duration:0.40)
        fall.timingMode = .easeIn
        shell.runAction(.group([fall,.rotateBy(x:0,y:0.85,z:0,duration:0.40)]))
        Task { @MainActor [weak controls] in
            try? await Task.sleep(for:.milliseconds(790))
            shell.removeFromParentNode()
            if controls?.fallingPod == id { controls?.fallingPod = nil }
        }
    }

    private static let faerieGlimmer: SCNGeometry = {
        var star = ScenicMesh()
        star.vertex(.zero,normal:[0,0,1],u:0,v:0,color:0xFFFFEF)
        for i in 0..<8 {
            let angle = Float(i)*Float.pi/4
            let r: Float = i.isMultiple(of:2) ? 1 : 0.20
            star.vertex([r*cos(angle)*0.74,r*sin(angle),0],normal:[0,0,1],u:0,v:0,
                        color:i.isMultiple(of:2) ? 0xFFC45F : 0xFFEEB1)
            star.indices += [0,UInt32(i+1),UInt32((i+1)%8+1)]
        }
        let geometry = star.geometry(), ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.isDoubleSided = true
        ink.writesToDepthBuffer = false
        geometry.firstMaterial = ink
        return geometry
    }()

    private func faerieSparks(at point: SCNVector3) {
        let burst = SCNNode()
        burst.position = point
        burst.simdOrientation = cameraRig.presentation.simdWorldOrientation
        inhabitants.addChildNode(burst)
        let reduced = UIAccessibility.isReduceMotionEnabled
        for i in 0..<(reduced ? 9 : 27) {
            let spark = SCNNode(geometry:Self.faerieGlimmer)
            spark.castsShadow = false
            spark.categoryBitMask = 2
            burst.addChildNode(spark)
            let center = i == 0
            let angle = Float(i)*2.39996 + Float.random(in:-0.09...0.09)
            let reach: Float = center ? 0 : Float.random(in:0.55...1.72)*(reduced ? 0.34 : 1)
            let size: Float = center ? 0.45 : Float.random(in:0.052...0.145)
            spark.simdScale = .init(repeating:size)
            spark.eulerAngles.z = angle*0.42
            let life = center ? 0.23 : Double.random(in:0.38...0.65)
            let drift = SCNAction.move(to:.init(reach*cos(angle),reach*sin(angle),0.03),duration:life)
            drift.timingMode = .easeOut
            let twinkle = SCNAction.sequence([.wait(duration:life*0.32),.group([
                .scale(to:CGFloat(size*0.20),duration:life*0.68),.fadeOut(duration:life*0.68)])])
            spark.runAction(.group([drift,twinkle]))
        }
        burst.runAction(.sequence([.wait(duration:0.68),.removeFromParentNode()]))
    }

    private static var tapRewardBadges: [Int: SCNPlane] = [:]

    private static func tapRewardBadge(for spores: Int) -> SCNPlane {
        if let badge = tapRewardBadges[spores] { return badge }
        let amount = spores.formatted(.number.sign(strategy: .always())) as NSString
        let ink: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 24, weight: .heavy), .foregroundColor: pigment(0xFFE9AF)
        ]
        let size = CGSize(width: 50 + ceil(amount.size(withAttributes: ink).width), height: 44)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            let pill = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1), cornerRadius: 21)
            pigment(0x282136, alpha: 0.94).setFill()
            pill.fill()
            pigment(0xE8BF78).setStroke()
            pill.lineWidth = 2
            pill.stroke()
            UIImage(named: RanchIcon.spores.assetName)?.draw(in: CGRect(x: 7, y: 6, width: 32, height: 32))
            amount.draw(at: CGPoint(x: 40, y: 7), withAttributes: ink)
        }
        let plane = SCNPlane(width: 0.56 * size.width / size.height, height: 0.56)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.writesToDepthBuffer = false
        plane.firstMaterial = material
        tapRewardBadges[spores] = plane
        return plane
    }

    private func showTapReward(_ spores: Int, for actor: Actor) {
        let badge = SCNNode(geometry: Self.tapRewardBadge(for: spores))
        let name = "tap-reward-" + actor.creature.name
        inhabitants.childNode(withName: name, recursively: false)?.removeFromParentNode()
        badge.name = name
        badge.categoryBitMask = 2
        badge.castsShadow = false
        badge.constraints = [SCNBillboardConstraint()]
        badge.simdPosition = PlanetSurface.point(actor.position, ground(actor.position) + 1.4)
        inhabitants.addChildNode(badge)
        if !UIAccessibility.isReduceMotionEnabled {
            let drift = PlanetSurface.normal(actor.position) * 0.75
            badge.runAction(.move(by: SCNVector3(drift), duration: 0.77))
        }
        badge.runAction(.sequence([.wait(duration: 0.45), .fadeOut(duration: 0.32), .removeFromParentNode()]))
    }

    private func perform(on actor: Actor) {
        switch actor.creature {
        case .resident(let mold):
            if let spores = game.tapResident(mold.id) { showTapReward(spores, for: actor) }
            let away = actor.position-player
            actor.direction = simd_length_squared(away)>0.001 ? atan2(away.x,away.y) : facing
            actor.escapeUntil = phase+0.55
            actor.dartUntil = phase+0.35
            actor.boop = 0.33
            play(.boop, at:actor.position)
        case .wild(let nest):
            if !actor.revealed, let cover = actor.hidingPlace {
                reveal(actor,from:cover)
            } else {
                guard catchAction == nil, zapperAction == nil, game.isAvailable(nest) else { return }
                velocity = .zero
                waypoints.removeAll()
                clickTarget = nil
                catchAction = CatchAction(actor,nest,phase)
                actor.settleMotion(at:phase,reduced:UIAccessibility.isReduceMotionEnabled)
            }
        }
    }

    private func reveal(_ actor: Actor, from cover: HidingPlace) {
        let hop: RevealHop
        let reduced = UIAccessibility.isReduceMotionEnabled
        switch cover {
        case .canopy(let plant,let motion,let rest):
            let base = PlanetSurface.chart(plant.simdPosition,near:actor.home.y)
            hop = RevealHop(began:phase,from:base,underground:false)
            let loose = plant !== motion
            let shake = SCNAction.customAction(duration:0.42) { node,elapsed in
                let t = min(1,Float(elapsed)/0.42)
                let angle = sin(t*3 * .pi)*(1-t)*(reduced ? 0.035 : 0.20)
                node.simdOrientation = rest*simd_quatf(angle:angle,axis:[0,0,1])
                if loose { node.simdPosition = [angle*0.72,abs(angle)*0.15,0] }
            }
            motion.runAction(shake,forKey:"nest-reveal")
        case .burrow(let mound):
            hop = RevealHop(began:phase,from:actor.home,underground:true)
            mound.runAction(.sequence([.fadeOut(duration:0.31),.removeFromParentNode()]))
        }
        actor.revealed = true
        coverSettled = false
        actor.revealHop = hop
        actor.restUntil = phase+3.2
        actor.node.isHidden = false
        actor.shadow.isHidden = false
        animateReveal(actor,hop,reduced:reduced)
        burst(at:position(of:hop.from,lift:0.24),color:game.state.habitat.palette.path,power:0.72)
        play(.reveal, at:hop.from)
    }

    private func animateReveal(_ actor: Actor, _ hop: RevealHop, reduced: Bool) {
        let t = min(1,(phase-hop.began)/0.42)
        let travel = t*t*(3-2*t)
        let offset = actor.position-hop.from
        let point = hop.from+offset*travel
        let bounce = sin(t * .pi)
        let lift = bounce*(reduced ? 0.24 : 0.72)-(hop.underground ? 0.28*(1-t) : 0)
        let yaw = simd_length_squared(offset) > 0.01 ? atan2(offset.x,offset.y) : actor.yaw
        place(actor.node,at:point,lift:lift,yaw:yaw)
        actor.node.simdScale = .init(repeating:0.70*(0.76+0.24*t+0.19*bounce))
        place(actor.shadow,at:point,lift:0.034)
        actor.shadow.simdOrientation *= simd_quatf(angle:-.pi/2,axis:[1,0,0])
        actor.shadow.opacity = CGFloat(0.71-0.36*bounce)
        if t == 1 { actor.revealHop = nil; actor.yaw = yaw }
    }

    private func clearCatch() {
        controls.showingCatch = false
        if let action = catchAction, action.captured { action.actor.node.removeFromParentNode() }
        keeper?.net.grip.isHidden = true
        catchAction = nil
    }

    private func animateCatch() {
        guard let action = catchAction, let keeper else { return }
        let age = phase-action.start
        func ease(_ start: Float,_ end: Float) -> Float {
            let t = min(1,max(0,(age-start)/(end-start)))
            return t*t*(3-2*t)
        }
        let draw = ease(0,0.23), strike = ease(0.23,0.48), lift = ease(0.56,0.94), stow = ease(1.06,1.30)
        let accent: Float = UIAccessibility.isReduceMotionEnabled ? 0.45 : 1
        let brace = (strike-lift)*accent
        keeper.body.eulerAngles.x += 0.38*brace - 0.09*(draw-strike)*accent
        keeper.body.eulerAngles.y += (0.48*(draw-strike)-0.27*(strike-stow))*accent
        keeper.neck.eulerAngles.x += 0.09*brace
        keeper.arms[1].eulerAngles = .init(-0.16-2.13*draw+1.39*strike-0.36*lift+1.10*stow,0,0.19+0.47*(draw-strike))
        keeper.elbows[1].eulerAngles.x = -0.19-0.70*draw+0.75*strike-0.54*lift+0.49*stow
        keeper.arms[0].eulerAngles.x += 0.48*brace
        let feet = [gait.foot(0),gait.foot(1)]
        keeper.pelvis.position.y -= 0.093*brace
        for (i,step) in feet.enumerated() where !keeper.flies {
            let x = keeper.legs[i].hip.position.x
            let yaw = keeperYaw
            let footPoint = player + TrailPoint(x*cos(yaw),-x*sin(yaw))*KeeperGait.modelScale
            let slope = (ground(footPoint)-ground(player))/KeeperGait.modelScale
            keeper.legs[i].place(ankleTarget:[x,step.ankleHeight+slope,0.019+step.ankleForward],roll:step.roll,pelvis:keeper.pelvis)
        }
        let ground = position(of:action.actor.position,lift:0.085)
        let contact = keeper.root.simdConvertPosition([ground.x,ground.y,ground.z],from:inhabitants)
        let ready = SIMD3<Float>(0.78,0.96,-0.48), high = SIMD3<Float>(0.92,2.15,-0.26)
        let display = SIMD3<Float>(0.77,1.53,0.88)
        let rim = ready+(high-ready)*draw+(contact-high)*strike+(display-contact)*lift+(ready-display)*stow
        keeper.net.grip.isHidden = false
        keeper.net.grip.opacity = CGFloat(min(1,age/0.075)*(1-stow))
        keeper.net.place(rim:rim,tilt:-0.60*draw+0.60*strike-2.10*lift,bank:0.35*(draw-strike),on:keeper.root)
        let mold = action.actor.node
        if !action.captured {
            let groundPoint = PlanetSurface.point(action.actor.position,self.ground(action.actor.position))
            mold.simdPosition = action.origin+(groundPoint-action.origin)*draw
            mold.simdScale = [1-0.22*strike,1-0.48*strike,1-0.22*strike]
            guard age >= 0.48 else { return }
            let challenge = game.riftJourney.challenge
            if game.expedition.catches > 0 || challenge,
               action.actor.dodges < (challenge ? 3 : 2), phase >= action.actor.restUntil,
               Double.random(in:0..<1) < game.moldDodgeChance(action.nest.kind) {
                let actor = action.actor, away = actor.position-player
                actor.dodges += 1
                actor.direction = atan2(away.x,away.y) + .random(in:-0.8...0.8)
                actor.dartUntil = phase + (challenge ? 0.84 : 0.55)
                actor.escapeUntil = actor.dartUntil
                actor.restUntil = phase+2.8
                actor.boop = 0.36
                play(.dodge, at:actor.position)
                clearCatch()
                return
            }
            guard game.catchMold(action.nest) else { clearCatch(); return }
            controls.showingCatch = true
            action.captured = true
            action.pickup = keeper.net.basket.simdConvertPosition(mold.simdWorldPosition,from:nil)
            actors.removeValue(forKey:action.nest.id)
            action.actor.shadow.removeFromParentNode()
            action.actor.hidingPlace?.discard()
            keeper.net.basket.addChildNode(mold)
            feedback.impactOccurred(intensity:0.7)
            burst(at:ground,color:action.nest.kind.entry.color,power:0.60)
            play(.catchMold, at:action.actor.position)
        }
        let tuck = ease(0.48,0.76)
        let center = action.pickup + (SIMD3<Float>(0,0.37,0.025)-action.pickup)*tuck
        mold.simdOrientation = keeper.net.basket.simdWorldOrientation.inverse * keeper.root.simdWorldOrientation * simd_quatf(angle:.pi,axis:[0,1,0])
        let size = (0.74-0.34*tuck)*(1-stow)
        mold.simdScale = [size,size*(0.68+0.32*tuck),size]
        mold.simdPosition = center - mold.simdOrientation.act([0,size*0.48*tuck,0])
        if age >= 1.30 { clearCatch() }
    }

    private func fireKeeperZapper() {
        guard var action = zapperAction, let keeper else { return }
        let age = phase - action.startedAt
        if age >= 0.44 {
            zapperAction = nil
            return
        }

        guard let enemy = enemies[action.target], enemy.meal?.full != true else { return }
        let aim = wormImpact(enemy)
        let target = SIMD3<Float>(aim.x,aim.y,aim.z)
        let direction = target - keeper.zapper.simdWorldPosition
        if simd_length_squared(direction) > 0.001 {
            let forward = simd_normalize(direction)
            let upAxis = PlanetSurface.frame(player).act([0,1,0])
            let referenceUp = abs(simd_dot(forward,upAxis)) < 0.98 ? upAxis : PlanetSurface.frame(player).act([0,0,1])
            let right = simd_normalize(simd_cross(referenceUp,forward))
            let up = simd_cross(forward,right)
            keeper.zapper.simdWorldOrientation = simd_quatf(simd_float3x3(columns:(right,up,forward)))
        }
        guard !action.fired, age >= 0.115 else { return }
        action.fired = true
        zapperAction = action
        zap(enemy,from:keeper.muzzle.worldPosition,damage:nil,tint:0x7DEDD8)
    }

    private func wormImpact(_ enemy: Enemy) -> SCNVector3 {
        enemy.model.head.convertPosition(.init(0,0,0.28),to:nil)
    }

    private func zap(_ enemy: Enemy, from origin: SCNVector3, damage: Int?, tint: UInt32) {
        if !UIAccessibility.isReduceMotionEnabled {
            let flash = art.oval(inhabitants,0xC9FFEF,origin.x,origin.y,origin.z,0.088,0.088,0.088,glow:true)
            flash.castsShadow = false
            flash.runAction(.sequence([.group([.scale(by:1.8,duration:0.13),.fadeOut(duration:0.13)]),.removeFromParentNode()]))
        }
        let at = wormImpact(enemy)
        let a = SIMD3<Float>(origin.x,origin.y,origin.z)
        let b = SIMD3<Float>(at.x,at.y,at.z)
        if simd_distance(a,b) > 0.001 {
            let ray = art.beam(inhabitants,tint,a,b,0.041)
            ray.geometry?.firstMaterial = art.material(tint,glow:true)
            ray.castsShadow = false
            ray.runAction(.sequence([.fadeOut(duration:0.18),.removeFromParentNode()]))
            let core = art.beam(inhabitants,0xEEFFF5,a,b,0.014)
            core.geometry?.firstMaterial = art.material(0xEEFFF5,glow:true)
            core.castsShadow = false
            core.runAction(.sequence([.fadeOut(duration:0.12),.removeFromParentNode()]))
        }
        let defeated = game.hitWorm(enemy.worm.id,damage:damage)
        enemy.hit = 0.29
        burst(at:at,color:tint,power:defeated ? 1.3 : 0.55)
        if damage == nil {
            feedback.impactOccurred(intensity:defeated ? 0.94 : 0.46)
        }
        play(.zap, at:PlanetSurface.chart(a,near:player.y))
        if defeated { removeEnemy(enemy.worm.id,burrowing:false) }
        sync()
    }

    private func burst(at point: SCNVector3, color: UInt32, power: Float) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let normal = simd_normalize(SIMD3<Float>(point))
        let frame = simd_quatf(from:[0,1,0],to:normal)
        for i in 0..<7 {
            let angle = Float(i) * 0.897
            let size: Float = i.isMultiple(of:3) ? 0.084 : 0.051
            let start = SIMD3<Float>(point)+normal*0.19
            let seed = art.oval(inhabitants,color,start.x,start.y,start.z,size,size,size,glow:true)
            seed.castsShadow = false
            seed.runAction(.sequence([.group([.move(by:SCNVector3(frame.act([cos(angle)*power,power*0.87,sin(angle)*power])),duration:0.48),
                                                .fadeOut(duration:0.50)]),.removeFromParentNode()]))
        }
    }

    private func pop(_ text: String, over world: SCNVector3, color: UInt32) {
        let p = SIMD3<Float>(world)
        let point = projectPoint(SCNVector3(p+simd_normalize(p)*1.04))
        let label = UILabel()
        label.attributedText = .init(string:text,attributes:[
            .font:UIFont.roundedBold(size:18),.foregroundColor:pigment(color),
            .strokeColor:pigment(0x4D395E),.strokeWidth:-5
        ])
        label.sizeToFit()
        label.center = .init(x:CGFloat(point.x),y:CGFloat(point.y))
        label.isUserInteractionEnabled = false
        addSubview(label)
        let reduced = UIAccessibility.isReduceMotionEnabled
        UIView.animate(withDuration:0.57,delay:0.18,options:[.allowUserInteraction]) {
            if !reduced { label.center.y -= 28 }
            label.alpha = 0
        } completion: { _ in label.removeFromSuperview() }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard isActive, flight == nil, !controls.fainting, bounds.contains(touch.location(in:self)) else { return false }
        if gestureRecognizer is UITapGestureRecognizer { touchedFaerie = faerie(at:touch.location(in:self)) }
        return true
    }

    private func faerie(at tap: CGPoint) -> SCNNode? {
        guard let faerie else { return nil }
        let world = faerie.presentation.simdWorldPosition
        guard simd_dot(world,cameraRig.simdPosition-world)>0 else { return nil }
        let p = projectPoint(SCNVector3(world))
        guard (0..<1).contains(p.z), hypot(tap.x-CGFloat(p.x),tap.y-CGFloat(p.y)) <= 27 else { return nil }
        return faerie
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        gestureRecognizer is TrailPinchGesture || other is TrailPinchGesture
    }

    func adjustZoom(by factor: Float) {
        guard flight == nil else { return }
        applyZoom(zoom / factor)
        storeZoom()
    }

    private func applyZoom(_ distance: Float) {
        buildingReveal?.isPaused = false
        buildingReveal = nil
        zoomGoal = nil
        arrivalHold = 0
        constructionFocus = nil
        zoom = min(orbitZoom,max(0.59,distance))
        setCamera(at: focus)
    }

    private func storeZoom() {
        if zoom < 2.3 { closeZoom = zoom; UserDefaults.standard.set(Double(zoom),forKey:"ranch.planetZoom") }
        controls.zoomPercent = Int((Self.defaultZoom / zoom * 100).rounded())
    }

    @objc private func changeZoom(_ gesture: TrailPinchGesture) {
        switch gesture.state {
        case .began:
            pinchStart = zoom
            pinching = true
            motion = .zero
            velocity = .zero
            waypoints.removeAll()
            clickTarget = nil
        case .changed:
            applyZoom(pinchStart / Float(gesture.scale))
        case .ended:
            applyZoom(pinchStart / Float(gesture.scale))
            pinching = false
            storeZoom()
        case .cancelled, .failed:
            pinching = false
            storeZoom()
        default: break
        }
    }

    @objc private func dragToMove(_ recognizer: UIPanGestureRecognizer) {
        guard flight == nil, !pinching, catchAction == nil else { return }
        switch recognizer.state {
        case .began,.changed:
            if case .inspect = controls.sentryInteraction { closeSentry() }
            waypoints = []
            clickTarget = nil
            let delta = recognizer.translation(in:self)
            let v = TrailPoint(Float(delta.x),Float(delta.y))
            let scale = max(62,simd_length(v))
            motion = (compassRight*v.x + compassDown*v.y) / scale
        default:
            motion = .zero
        }
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        guard isActive, flight == nil, riftRelease == nil else { return }
        let at = recognizer.location(in:self)
        if let faerie, touchedFaerie === faerie || self.faerie(at:at) === faerie {
            touchedFaerie = nil
            collectFaerie()
            return
        }
        let hits = hitTest(at,options:[.searchMode:SCNHitTestSearchMode.all.rawValue,.ignoreHiddenNodes:true,.categoryBitMask:1])
        var nearest: Target?
        var closest: CGFloat = 19
        func consider(_ kind: Target, _ world: SCNVector3) {
            let v = SIMD3<Float>(world)
            guard simd_dot(v,cameraRig.simdPosition-v) > 0 else { return }
            let screen = projectPoint(world)
            let distance = hypot(CGFloat(screen.x)-at.x, CGFloat(screen.y)-at.y)
            if distance < closest, screen.z >= 0 && screen.z < 1 {
                nearest = kind
                closest = distance
            }
        }
        let placing: Bool
        if case .place = controls.sentryInteraction { placing = true } else { placing = false }
        if case .inspect = controls.sentryInteraction { closeSentry() }
        if !placing, let door = worldPoint(for:.hideaway) {
            consider(.hideaway,position(of:door,lift:0.44))
        }
        for enemy in enemies.values where !placing && enemy.meal?.full != true {
            consider(.worm(enemy.worm.id),wormImpact(enemy))
        }
        if let nearest { pursue(nearest); return }
        var direct: Target?
        var creek = false
        var waterPoint: SIMD3<Float>?
        var groundPoint: SIMD3<Float>?
        var tappedBridge: TrailCrossing?
        var longitude = player.y
        hitLoop: for hit in hits {
            var ancestor: SCNNode? = hit.node
            while let node = ancestor, node !== inhabitants {
                if let name = node.name, name.hasPrefix("bridge:"), let id = Int(name.dropFirst(7)),
                   let span = map.crossings.first(where:{ $0.area == id }) {
                    tappedBridge = span
                    longitude = span.start.y
                    groundPoint = SIMD3<Float>(hit.worldCoordinates)
                    break hitLoop
                }
                if let name = node.name, name.hasPrefix("land:"), let y = Float(name.dropFirst(5)) {
                    longitude = y
                    groundPoint = SIMD3<Float>(hit.worldCoordinates); break hitLoop
                }
                if node.name == "ground" || node.name == "creek" {
                    creek = node.name == "creek"
                    groundPoint = SIMD3<Float>(hit.worldCoordinates)
                    break hitLoop
                }
                if node.name == "ocean" { waterPoint = SIMD3<Float>(hit.worldCoordinates); break hitLoop }
                if placing { ancestor = node.parent; continue }
                if let name = node.name, name.hasPrefix("canopy:") {
                    let id = String(name.dropFirst(7))
                    if let actor = actors[id], !actor.revealed, node.presentation.opacity > 0.25 {
                        if direct == nil { direct = .mold(id) }
                        break
                    }
                }
                if let name = node.name, let target = Target(nodeName:name), worldPoint(for:target) != nil {
                    if case .worm = target { pursue(target); return }
                    if direct == nil { direct = target }
                    break
                }
                ancestor = node.parent
            }
        }
        if placing {
            placementPoint = groundPoint.map { PlanetSurface.chart($0,near:longitude) }
            updatePlacement()
            return
        }
        if let direct { pursue(direct); return }
        for actor in actors.values where tappedBridge == nil {
            if actor.revealed {
                if actor.revealHop == nil { consider(.mold(actor.creature.name),actor.node.convertPosition(.init(0,0.66,0),to:nil)) }
            } else if let point = actor.hidingPlace?.tapPoint {
                consider(.mold(actor.creature.name),point)
            }
        }
        if sanctuary != nil && tappedBridge == nil {
            for index in 0..<RiftJourney.guardianCount {
                let target: Target = game.riftJourney.released.contains(index) ? .guardian(index) : .crystalPrison(index)
                if let point = worldPoint(for: target) {
                    consider(target, position(of: point, lift: 1.3))
                }
            }
        }
        if let nearest { pursue(nearest); return }

        guard let point = groundPoint else {
            if let waterPoint { markTap(.water,at:waterPoint) }
            return
        }
        var projected = PlanetSurface.chart(point,near:longitude)
        if let span = tappedBridge {
            let t = min(1,max(0,span.lineProgress(projected))), margin = span.width*0.5-0.32
            projected = span.point(at:t,offset:max(-margin,min(margin,span.offset(of:projected,at:t))))
        }
        if let gate = map.crossings.first(where:{ map.areas[$0.area].cost > 0 && simd_distance(projected,$0.gate) < 1.45 && worldPoint(for:.gate($0.area)) != nil }) {
            pursue(.gate(gate.area))
            return
        }
        guard map.height(at:projected,gates:game.expedition.gates) != nil else {
            markTap(.blocked,at:point)
            return
        }
        if simd_distance(player,projected) < 0.08 {
            clickTarget = nil; waypoints = []
            markTap(creek ? .water : .steps,at:point)
            return
        }
        if creek { markTap(.water,at:point) }
        let path = travelPath(to:projected,requireComplete:true)
        guard let end = path.last, simd_distance(end,projected) < 0.65 else {
            markTap(.blocked,at:point)
            return
        }
        clickTarget = nil
        waypoints = path
        if !creek { markTap(.steps,at:SIMD3(position(of:end,lift:0.035))) }
    }

    private func markTap(_ kind: TrailTapMark, at point: SIMD3<Float>) {
        let mark = art.trailTapMark(kind,reduced:UIAccessibility.isReduceMotionEnabled)
        let up = simd_normalize(point)
        mark.simdPosition = point+up*0.055
        if kind == .steps {
            let frame = PlanetSurface.frame(PlanetSurface.chart(point,near:player.y))
            mark.simdOrientation = frame*simd_quatf(angle:keeperYaw,axis:[0,1,0])
        } else {
            mark.simdOrientation = simd_quatf(from:[0,1,0],to:up)
        }
        inhabitants.addChildNode(mark)
    }

    private func pursue(_ target: Target) {
        if target == .faerie { collectFaerie(); return }
        if targetIsClose(target) {
            clickTarget = nil
            waypoints.removeAll()
            perform(target)
        } else if let point = worldPoint(for:target) {
            clickTarget = target
            nextPursuit = phase
            waypoints = travelPath(to:point)
        }
    }
}

private extension UIFont {
    static func roundedBold(size: CGFloat) -> UIFont {
        let base = UIFont.systemFont(ofSize:size,weight:.heavy)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor:$0,size:size) } ?? base
    }
}
