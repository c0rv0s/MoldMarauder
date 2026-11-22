import SceneKit
import SwiftUI

struct RiftOfferCard: View {
    let game: RanchGame
    let offer: RiftOffer
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        RiftModal(cancel: cancel) {
            switch offer {
            case .prison(let index):
                MoldBadge(kind: .metaphase, size: 66, locked: false).accessibilityHidden(true)
                Text("Free this Guardian?").font(RanchTheme.title(25)).accessibilityAddTraits(.isHeader)
                Text("\(game.coreDiscovered)/\(MoldKind.coreCount) core species · \(game.state.crystals)/\(RiftJourney.crystalPrice) phase crystals")
                    .foregroundStyle(RanchTheme.mint).monospacedDigit()
                if game.riftJourney.passage != .seeking {
                    Text("Cross the Rift and finish the ten-planet expedition again to release another Guardian.")
                } else if game.coreDiscovered < MoldKind.coreCount || game.state.crystals < RiftJourney.crystalPrice {
                    Text("Complete the core field guide and gather 100 phase crystals. New core species earn one crystal each. Invisible Mold hatchlings earn 12.")
                } else {
                    Text("Break its crystal prison to permanently add 20% to spore production.")
                }
                buttons(String(localized: "Spend \(RiftJourney.crystalPrice) phase crystals"),
                        enabled: game.canFreeGuardian(index))
            case .portal:
                Text("The Rift").font(RanchTheme.title(28)).accessibilityAddTraits(.isHeader)
                switch game.riftJourney.passage {
                case .returnRequired:
                    Text("Return to Gloamwell Wood and raise a new ranch. Your routes, herds, upgrades, and field discoveries start over. Your guardians, phase crystals, diamonds, and offline harvest tier carry over.")
                    buttons(String(localized: "Begin next expedition"))
                case .finaleReady, .complete:
                    Text("Beyond the Rift, a crystal road leads into the Hollow.")
                    buttons(String(localized: "Enter the Hollow"))
                default:
                    Text("Free a Guardian from one of the purple crystals to open the Rift.")
                    Button("Close", action: cancel).buttonStyle(RanchActionStyle())
                }
            }
        }
    }

    private func buttons(_ title: String, enabled: Bool = true) -> some View {
        VStack(spacing: 8) {
            Button(title, action: confirm).buttonStyle(RanchActionStyle(color: RanchTheme.mint)).disabled(!enabled)
            Button("Cancel", action: cancel).buttonStyle(RanchActionStyle(color: RanchTheme.muted))
        }
    }
}

struct RiftModal<Content: View>: View {
    var cancel: (() -> Void)?
    var alignment: Alignment = .center
    var dim: Double = 0.56
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: alignment) {
            Color.black.opacity(dim).ignoresSafeArea().accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                card
                ScrollView { card }.scrollBounceBehavior(.basedOnSize)
            }
            .frame(maxWidth: 390)
            .padding(18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { cancel?() }
    }

    private var card: some View {
        VStack(spacing: 14, content: content)
            .font(RanchTheme.body(15))
            .multilineTextAlignment(.center)
            .foregroundStyle(RanchTheme.cream)
            .padding(22)
            .frame(maxWidth: .infinity)
            .background(RanchTheme.panel, in: .rect(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color(pigment(0xA784FF)).opacity(0.62)) }
    }
}

struct RiftVision: View {
    let journey: RiftJourney
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var materialized = false

    var body: some View {
        RiftModal(cancel: dismiss) {
            KingSilhouette()
                .frame(height: 176)
                .opacity(materialized ? 1 : 0.18)
                .accessibilityHidden(true)
            Text("Mold King").font(RanchTheme.title(26)).accessibilityAddTraits(.isHeader)
            if journey.passage == .finaleReady {
                Text("“All nine are free. Step through the Rift and follow the crystal road through the Hollow. I’ll be waiting.”")
            } else {
                Text("“I felt a chain break. Step through the Rift and conquer the ten planets once more. Another Guardian will be waiting when you return.”")
            }
            VStack(spacing: 5) {
                Text("\(journey.released.count)/\(RiftJourney.guardianCount) Guardians freed")
                Text("+20% spore production · +\(journey.bonusPercent)% total")
            }
            .font(RanchTheme.body(14, weight: .heavy))
            .foregroundStyle(RanchTheme.mint)
            Button("Continue", action: dismiss).buttonStyle(RanchActionStyle())
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.85)) { materialized = true }
        }
    }
}

private struct KingSilhouette: View {
    @State private var vision = KingSilhouetteScene()

    var body: some View {
        SceneView(scene: vision.scene, pointOfView: vision.camera)
            .mask {
                Ellipse().fill(RadialGradient(colors: [.white, .white, .clear], center: .center,
                                              startRadius: 30, endRadius: 127))
            }
            .allowsHitTesting(false)
    }
}

@MainActor
private struct KingSilhouetteScene {
    let scene = SCNScene()
    let camera = SCNNode()

    init() {
        let art = RanchArt()
        let king = art.mold(.god)
        let ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.diffuse.contents = pigment(0x180B2C)
        ink.isDoubleSided = true
        king.enumerateChildNodes { node, _ in
            guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
            geometry.materials = [ink]
            node.geometry = geometry
        }
        scene.rootNode.addChildNode(king)
        scene.background.contents = pigment(0x271946)
        let aura = art.oval(scene.rootNode, 0xA86ACB, 0, 1.09, -0.67, 1.14, 1.11, 0.055, glow: true)
        aura.geometry?.firstMaterial = art.material(0x9C68C8, glow: true)
        let ring = art.hoop(scene.rootNode, 0xEFB8FB, 1.15, 0.025, 0, 1.12, -0.60, glow: true)
        ring.eulerAngles.x = .pi / 2
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 2.75
        camera.position = .init(0, 1.1, 5)
        scene.rootNode.addChildNode(camera)
    }
}
