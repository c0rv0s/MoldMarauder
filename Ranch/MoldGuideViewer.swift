import SwiftUI

struct MoldGuideViewer: View {
    let kind: MoldKind
    let game: RanchGame
    let close: () -> Void
    @State private var azimuth = 0.0
    @State private var elevation = 0.0
    @GestureState private var drag = CGSize.zero

    private var known: Bool { game.state.discovered.contains(kind) }
    private var name: String { known ? kind.entry.name : String(localized: "Undiscovered mold") }
    private var yaw: Double { azimuth + drag.width * 0.012 }
    private func pitch(after distance: CGFloat) -> Double { min(0.85, max(-0.85, elevation + distance * 0.009)) }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: close) {
                        RanchIcon.close.view(size: 20)
                            .frame(width: 46, height: 46)
                            .background(RanchTheme.panel, in: .circle)
                    }
                    .buttonStyle(RanchMenuPress())
                    .accessibilityLabel(String(localized: "Close detail"))
                }
                if geometry.size.width > geometry.size.height {
                    HStack(spacing: 20) {
                        specimen
                        ScrollView { details }.frame(maxWidth: geometry.size.width * 0.43)
                    }
                } else {
                    specimen
                    ScrollView { details }
                        .frame(maxHeight: geometry.size.height * 0.30)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .foregroundStyle(RanchTheme.cream)
        .background {
            let tint = known ? Color(pigment(kind.entry.color)) : RanchTheme.muted
            RadialGradient(colors: [tint.opacity(0.26), .clear], center: .center, startRadius: 0, endRadius: 360)
                .background(RanchTheme.base).ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .accessibilityAction(.escape, close)
    }

    @ViewBuilder private var specimen: some View {
        if known {
            GeometryReader { stage in
                MoldSpecimenScene(kind: kind, yaw: yaw, pitch: pitch(after: drag.height),
                               aspect: max(1, stage.size.width) / max(1, stage.size.height))
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 2)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in
                    azimuth += value.translation.width * 0.012
                    elevation = pitch(after: value.translation.height)
                })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityIdentifier("guideMoldModel")
            .accessibilityValue(Text(verbatim: Angle.radians(yaw).degrees.formatted(.number.precision(.fractionLength(0))) + "°"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: azimuth += .pi / 4
                case .decrement: azimuth -= .pi / 4
                @unknown default: break
                }
            }
        } else {
            MoldSilhouette(kind: kind, size: 148)
                .overlay(alignment: .bottomTrailing) { RanchIcon.lock.view(size: 28) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
        }
    }

    private var details: some View {
        VStack(spacing: 9) {
            Text(name)
                .font(.system(.largeTitle, design: .serif, weight: .bold))
                .foregroundStyle(RanchTheme.cream)
                .accessibilityAddTraits(.isHeader)
            if known {
                Label(String(localized: "Drag to rotate"), systemImage: "rotate.3d")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(RanchTheme.honey)
                    .accessibilityHidden(true)
                let count = game.residents.filter { $0.kind == kind }.count
                Text(String(localized: "\(count) at this ranch · \(game.production(of: kind).formatted(.number.precision(.fractionLength(0...2)))) spores/s each"))
                Text(String(localized: "\(kind.disposition.name) · Bond level \(game.bondLevel(kind))"))
            }
            if kind.isSecret, let home = Habitat.allCases.first(where: { $0.secret.kind == kind }) {
                Text(game.finds.visited.contains(home) ? home.secret.name + " · " + home.trail.name : String(localized: "A hidden habitat on \(home.trail.name)"))
            }
            if let home = kind.wildHome {
                if home.habitat.endemicSpecies.contains(kind) { Text(String(localized: "Native only to \(home.habitat.name)")) }
                let area = home.habitat.trail.areas[home.nest.area]
                Text(String(localized: "\(area.name), \(home.habitat.trail.name) · \(home.nest.behavior.clue)"))
            }
            if !kind.entry.parents.isEmpty && game.canBreed(kind) {
                let names = kind.entry.parents.map { game.state.discovered.contains($0) ? $0.entry.name : "?" }
                Text(String(localized: "Parents: \(names.formatted(.list(type: .and)))"))
            } else if kind == .star {
                Text(String(localized: "Reward for discovering all \(MoldKind.coreCount) core species."))
            } else if kind == .metaphase || kind == .god {
                Text(kind == .god ? String(localized: "Find the Mold King in the Hollow after all nine Guardians are free.") : String(localized: "Free a Guardian from a crystal on Seamwatch Crown."))
            }
        }
        .font(.subheadline)
        .foregroundStyle(RanchTheme.muted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 540)
        .padding(.bottom, 8)
    }
}
