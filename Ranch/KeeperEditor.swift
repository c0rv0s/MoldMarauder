import SceneKit
import SwiftUI

struct KeeperEditor: View {
    let library: RanchLibrary
    let store: RanchStore
    private var ownedOutfits: Set<KeeperOutfit> { library.game.ownedOutfits }
    let firstVisit: Bool
    let showSaves: (() -> Void)?
    let onSave: (KeeperAppearance) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var look: KeeperAppearance
    @State private var turn = 0

    @State private var previewOutfit: KeeperOutfit?
    @ScaledMetric(relativeTo: .caption) private var tileWidth = 92.0

    init(initial: KeeperAppearance, library: RanchLibrary, store: RanchStore, firstVisit: Bool, showSaves: (() -> Void)? = nil, onSave: @escaping (KeeperAppearance) -> Void) {
        _look = State(initialValue: initial)
        self.library = library
        self.store = store
        self.firstVisit = firstVisit
        self.showSaves = showSaves
        self.onSave = onSave
    }

    private let paper = Color(red: 0.98, green: 0.94, blue: 0.86)
    private let ink = Color(red: 0.20, green: 0.16, blue: 0.22)
    private let spruce = Color(red: 0.13, green: 0.32, blue: 0.29)

    var body: some View {
        GeometryReader { proxy in
            let wide = verticalSize == .compact || proxy.size.width > proxy.size.height
            Group {
                if wide {
                    HStack(spacing: 0) {
                        portrait
                        choices.frame(width: min(425, proxy.size.width * 0.52))
                    }
                } else {
                    VStack(spacing: 0) {
                        portrait
                        choices.frame(height: min(firstVisit ? 373 : 520, proxy.size.height * (firstVisit ? 0.54 : 0.58)))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(paper.ignoresSafeArea())
        .onChange(of: ownedOutfits) {
            if let outfit = look.outfit, !ownedOutfits.contains(outfit) { look.outfit = nil }
        }
        .fullScreenCover(item: $previewOutfit) { outfit in
            KeeperWardrobe(library: library, store: store, startingAt: outfit, editing: look) { selection in
                look.outfit = selection
            }
        }
        .task {
            if !firstVisit { await store.load() }
        }
        .statusBarHidden()
        .preferredColorScheme(.light)
    }

    private var portrait: some View {
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors:[Color(pigment(0x80C7CF)),Color(pigment(0xA9D8C1)),Color(pigment(0xE4C991))],
                           startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea(edges:.top)
            KeeperPortrait(look: look, turn: turn)
                .accessibilityHidden(true)
            if let showSaves {
                HStack {
                    Button(action: showSaves) {
                        RanchIcon.saves.label(String(localized: "Saved games"), size: 22)
                            .font(.subheadline.bold()).padding(.horizontal, 12).frame(minHeight: 44)
                            .foregroundStyle(.white).background(.black.opacity(0.48), in: .capsule)
                    }
                    Spacer()
                }
                .padding(14)
            }
            Button { turn += 1 } label: {
                RanchIcon.turn.view(size: 28).frame(width: 44, height: 44)
                    .foregroundStyle(.white).background(.black.opacity(0.48), in: .circle)
            }
            .accessibilityLabel(String(localized: "Turn keeper"))
            .padding(14)
        }
        .overlay(alignment: .topLeading) {
            Text(String(localized: "Your keeper"))
                .font(.system(.largeTitle, design: .rounded, weight: .black))
                .foregroundStyle(paper).shadow(color: .black.opacity(0.48), radius: 4, y: 2)
                .padding(.horizontal, 23).padding(.top, 12)
                .accessibilityAddTraits(.isHeader)
        }
        .overlay(alignment: .topTrailing) {
            if !firstVisit {
                Button { dismiss() } label: {
                    RanchIcon.close.view(size: 21).frame(width: 44, height: 44)
                        .foregroundStyle(.white).background(.black.opacity(0.50), in: .circle)
                }
                .accessibilityLabel(String(localized: "Cancel")).padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(pigment(0x796273)))
    }

    private var choices: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if look.outfit?.isCharacter != true {
                        swatches(String(localized: "Skin tone"), selection: $look.skin)
                        swatches(String(localized: "Hair color"), selection: $look.hair)
                        HStack {
                            Text(String(localized: "Hairstyle")).font(.subheadline.bold())
                            Spacer()
                            HStack(spacing: 3) {
                                ForEach(KeeperCut.allCases, id: \.self) { cut in
                                    let selected = look.cut == cut
                                    Button { look.cut = cut } label: {
                                        Text(cut.name).font(RanchTheme.body(13, weight: .bold))
                                            .multilineTextAlignment(.center)
                                            .frame(maxWidth: .infinity, minHeight: 44)
                                            .foregroundStyle(selected ? paper : ink)
                                            .background(selected ? spruce : ink.opacity(0.07), in: .rect(cornerRadius:9))
                                    }
                                    .accessibilityAddTraits(selected ? .isSelected : [])
                                }
                            }
                            .frame(maxWidth: 254)
                        }
                    }
                    if look.outfit == nil {
                        swatches(String(localized: "Jacket"), selection: $look.jacket)
                    }
                    if !firstVisit || !ownedOutfits.isEmpty {
                        outfitGrid
                    }
                }
                .frame(maxWidth: 390)
                .frame(maxWidth: .infinity)
                .padding(.top, 15).padding(.horizontal, 20)
            }
            Button {
                onSave(look)
            } label: {
                HStack {
                    Spacer()
                    Text(firstVisit ? String(localized: "Start exploring") : String(localized: "Save keeper")).font(.headline)
                    (firstVisit ? RanchIcon.next : .selected).view(size: 24)
                    Spacer()
                }
                .frame(minHeight: 47)
                .foregroundStyle(paper).background(spruce, in: .capsule)
            }
            .padding(.vertical, 8).padding(.horizontal, 20).frame(maxWidth: 430)
        }
        .foregroundStyle(ink).background(paper)
        .buttonStyle(.plain)
    }

    private var outfitGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keeper wardrobe").font(.subheadline.bold())
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 8)], spacing: 8) {
                outfitTile(nil)
                ForEach(KeeperOutfit.allCases.filter { !firstVisit || ownedOutfits.contains($0) }) { outfit in
                    outfitTile(outfit)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func outfitTile(_ outfit: KeeperOutfit?) -> some View {
        let name = outfit?.name ?? String(localized: "Classic keeper")
        let id = outfit?.rawValue ?? "classic"
        let locked = outfit.map { !ownedOutfits.contains($0) } ?? false
        let selected = look.outfit == outfit
        let price = outfit.flatMap { store.outfitProducts[$0.productID]?.displayPrice }
        let tint = outfit.map { Color(pigment($0.colors.trim)) } ?? spruce
        return Button {
            if locked { previewOutfit = outfit } else { look.outfit = outfit }
        } label: {
            VStack(spacing: 4) {
                Image("OutfitCard-" + id)
                    .resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .background(.linearGradient(colors: [tint.opacity(0.68), tint],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette).foregroundStyle(.white, spruce)
                                .font(.body.bold()).padding(4)
                        }
                    }
                Text(name).font(.caption.bold()).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if locked {
                    Label(price ?? String(localized: "Locked"), systemImage: "lock.fill")
                        .font(.caption2.weight(.semibold)).foregroundStyle(ink.opacity(0.78))
                }
                Spacer(minLength: 0)
            }
            .padding(5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(selected ? spruce.opacity(0.12) : ink.opacity(0.045), in: .rect(cornerRadius: 14))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 14).strokeBorder(spruce, lineWidth: 2) }
            }
            .contentShape(.rect)
        }
        .accessibilityLabel(name)
        .accessibilityValue(locked ? [String(localized: "Locked"), price].compactMap { $0 }.joined(separator: ", ") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("keeperTile-" + id)
    }

    private func swatches<S: KeeperSwatch>(_ title: String, selection: Binding<S>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.subheadline.bold())
                Spacer()
                Text(selection.wrappedValue.name).font(.footnote).foregroundStyle(ink.opacity(0.74))
            }
            HStack(spacing: 0) {
                ForEach(Array(S.allCases), id: \.self) { swatch in
                    let selected = selection.wrappedValue == swatch
                    Button { selection.wrappedValue = swatch } label: {
                        ZStack {
                            Circle().fill(Color(pigment(swatch.color)))
                                .overlay { Circle().strokeBorder(ink.opacity(0.15)) }.frame(width: 29, height: 29)
                            if selected { Circle().strokeBorder(spruce, lineWidth: 2).frame(width: 36, height: 36) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                    }
                    .accessibilityLabel(String(localized: "\(title), \(swatch.name)"))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

struct KeeperPortrait: UIViewRepresentable {
    let look: KeeperAppearance
    let turn: Int
    var active = true

    final class Coordinator {
        let art = RanchArt()
        let pivot = SCNNode()
        var appearance: KeeperAppearance?
        var pose = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.accessibilityElementsHidden = true
        let scene = SCNScene()
        view.backgroundColor = .clear
        scene.background.contents = UIColor.clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.scene = scene
        let camera = SCNNode()
        let lens = SCNCamera()
        lens.usesOrthographicProjection = true
        lens.orthographicScale = 1.57
        lens.projectionDirection = .vertical
        camera.camera = lens
        camera.position = .init(0,1.86,5)
        camera.look(at: .init(0,1.05,0))
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera
        let art = context.coordinator.art
        scene.rootNode.addChildNode(art.keeperStand())
        scene.rootNode.addChildNode(context.coordinator.pivot)
        for (type, tint, strength, angle): (SCNLight.LightType, UInt32, CGFloat, SCNVector3) in [
            (.ambient, 0xF9F0E8, 520, .init()),
            (.directional, 0xFFF5EA, 800, .init(-0.52,-0.55,0)),
            (.directional, 0xD0E8FF, 590, .init(-0.30,2.48,0))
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
        if studio.appearance != look {
            studio.pivot.childNodes.forEach { $0.removeFromParentNode() }
            let keeper = studio.art.keeper(look)
            if keeper.flies {
                keeper.pose(KeeperGait(), feet: [], reducedMotion: UIAccessibility.isReduceMotionEnabled)
            } else {
                keeper.body.eulerAngles = .init(0.012,0.065,-0.030)
                keeper.arms[0].eulerAngles.x = -0.25
                keeper.elbows[0].eulerAngles.x = -0.46
                keeper.arms[1].eulerAngles = .init(-0.13,0,0.68)
                keeper.elbows[1].eulerAngles = .init(-0.52,0,-1.36)
                keeper.legs[0].place(ankleTarget:[-KeeperGait.halfStance,0.113,0.094],roll:0,pelvis:keeper.pelvis)
                keeper.legs[0].hip.eulerAngles.y = -0.16
                keeper.legs[1].hip.eulerAngles.y = 0.13
            }
            studio.pivot.addChildNode(keeper.root)
            studio.appearance = look
        }
        view.scene?.isPaused = !active
        view.isPlaying = active && look.outfit != nil && !UIAccessibility.isReduceMotionEnabled
        SCNTransaction.begin()
        SCNTransaction.animationDuration = turn != studio.pose && !UIAccessibility.isReduceMotionEnabled ? 0.3 : 0
        studio.pivot.eulerAngles.y = -0.35 + Float(turn) * .pi / 2
        SCNTransaction.commit()
        studio.pose = turn
        view.setNeedsDisplay()
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.isPlaying = false
        view.scene = nil
    }
}
