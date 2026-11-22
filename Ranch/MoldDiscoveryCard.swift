import SwiftUI

struct StarfallOverlay: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .black.opacity(0.58), location: 0),
                               .init(color: .clear, location: 0.16),
                               .init(color: .clear, location: 0.79),
                               .init(color: .black.opacity(0.7), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Star Mold is landing"))
            .accessibilityAddTraits(.isModal)
    }
}

struct DiscoveryPresentation: ViewModifier {
    let game: RanchGame
    let discovery: MoldDiscovery?
    var inNursery = false
    var onStarfallReady: () -> Void = {}
    @State private var coveringNursery = false

    func body(content: Content) -> some View {
        if inNursery {
            content
                .onChange(of: discovery != nil, initial: true) { _, pending in coveringNursery = pending }
                .fullScreenCover(isPresented: $coveringNursery, onDismiss: {
                    if game.starfallReady { onStarfallReady() }
                }) {
                    if let next = game.nextDiscovery {
                        reveal(next).interactiveDismissDisabled()
                    }
                }
        } else {
            content
                .allowsHitTesting(discovery == nil)
                .accessibilityHidden(discovery != nil)
                .overlay {
                    if let discovery { reveal(discovery) }
                }
        }
    }

    private func reveal(_ next: MoldDiscovery) -> some View {
        MoldDiscoveryReveal(discovery: next) { game.acknowledgeDiscovery(next) }
            .id(next.kind)
            .accessibilityAddTraits(.isModal)
    }
}

private struct MoldDiscoveryReveal: View {
    let discovery: MoldDiscovery
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var revealed = false

    private var caught: Bool { discovery.source == .caught }
    private var arrived: Bool { discovery.source == .arrived }
    private var title: String {
        switch discovery.source {
        case .caught: String(localized: "New species caught!")
        case .hatched: String(localized: "New species hatched!")
        case .arrived, .starfall: String(localized: "New species discovered!")
        }
    }
    private var tint: Color { Color(pigment(discovery.kind.entry.color)) }

    var body: some View {
        GeometryReader { screen in
            let wide = screen.size.width > screen.size.height * 1.2
            let width = min(screen.size.width * (wide ? 0.49 : 1), 620)
            let height = min(screen.size.height * (wide ? 0.88 : 0.51), width * 1.18)
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            ScrollView {
                layout {
                    stage.frame(width: width, height: height)
                    VStack(spacing: 26) {
                        VStack(spacing: 8) {
                            Text(discovery.kind.entry.name)
                                .font(.system(.largeTitle, design: .serif, weight: .black))
                                .foregroundStyle(RanchTheme.cream)
                                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                            (arrived ? RanchIcon.faerie : caught ? RanchIcon.net : RanchIcon.incubator).label(title, size: 22)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(RanchTheme.honey)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleFocused)
                        Button(action: dismiss) {
                            HStack(spacing: 12) {
                                Text("Continue")
                                Image(systemName: "arrow.right").accessibilityHidden(true)
                            }
                            .frame(minWidth: 138, minHeight: 46)
                        }
                        .buttonStyle(RanchActionStyle())
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
                    .frame(maxWidth: wide ? 420 : 560)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: screen.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            GeometryReader { screen in
                Image(decorative: caught ? "GloamwellVista" : "PrismwoodVista")
                    .resizable().scaledToFill()
                    .frame(width: screen.size.width, height: screen.size.height)
                    .clipped()
                    .overlay {
                        LinearGradient(colors: [RanchTheme.base.opacity(0.52), RanchTheme.base.opacity(0.31),
                                                RanchTheme.base.opacity(0.91), RanchTheme.base],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .accessibilityAction(.escape, dismiss)
        .onAppear {
            titleFocused = true
            RanchSound.shared.play(.reveal)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.05)) { revealed = true }
        }
    }

    private var stage: some View {
        GeometryReader { area in
            ZStack {
                Ellipse()
                    .fill(.radialGradient(colors: [RanchTheme.honey.opacity(0.46), tint.opacity(0.28), .clear],
                                          center: .center, startRadius: 0, endRadius: min(area.size.width, area.size.height) * 0.48))
                DiscoverySpores(tint: tint, caught: caught, still: reduceMotion || scenePhase != .active)
                DiscoveryModel(discovery: discovery, progress: reduceMotion || revealed ? 1 : 0, size: area.size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct DiscoveryModel: View, Animatable {
    let discovery: MoldDiscovery
    var progress: Double
    let size: CGSize

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let caught = discovery.source == .caught
        let remaining = 1 - progress
        let yaw = -0.14 + remaining * (caught ? -2.7 : 0.7)
        let hop = caught ? 0 : sin(progress * .pi) * 0.12
        MoldSpecimenScene(kind: discovery.kind, yaw: yaw, pitch: remaining * 0.19,
                          aspect: max(size.width, 1) / max(size.height, 1))
            .scaleEffect(1 - remaining * (caught ? 0.52 : 0.74))
            .offset(y: size.height * (remaining * 0.16 - hop))
            .opacity(min(1, progress * 5))
    }
}

private struct DiscoverySpores: View {
    let tint: Color
    let caught: Bool
    let still: Bool
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { tick in
            let age = still ? 1.1 : max(0, tick.date.timeIntervalSince(start))
            Canvas { context, size in
                let side = min(size.width, size.height)
                let origin = CGPoint(x: size.width * 0.5, y: size.height * (caught ? 0.53 : 0.61))
                if !still && age < 1 {
                    let spread = 1 - pow(1 - age, 3)
                    let width = side * (0.10 + spread * 0.84)
                    let height = width * (caught ? 0.85 : 0.32)
                    let ring = CGRect(x: origin.x - width / 2,
                                      y: origin.y + (caught ? 0 : side * 0.12) - height / 2,
                                      width: width, height: height)
                    context.stroke(Path(ellipseIn: ring), with: .color(RanchTheme.honey.opacity(0.70 * (1 - age))),
                                   lineWidth: 1 + 3 * (1 - spread))
                }
                for i in 0..<32 {
                    let seed = Double(i)
                    let angle = seed * 2.39996
                    let travel = min(1, age / (0.7 + 0.06 * Double(i % 10)))
                    let outward = 1 - pow(1 - travel, 3)
                    let drift = age * (0.6 + Double(i % 4) * 0.12) + seed
                    let distance = side * (0.27 + 0.035 * Double(i % 7)) * outward
                    let center = CGPoint(x: origin.x + cos(angle) * distance + sin(drift) * 4,
                                         y: origin.y + sin(angle) * distance * 0.84 - side * (caught ? 0.02 : 0.10) * outward + cos(drift) * 5)
                    let glint = 0.5 + 0.5 * sin(drift * 1.8)
                    let radius = (i.isMultiple(of: 4) ? 4.5 : 2.1) * (0.7 + glint * 0.5)
                    let color = (i.isMultiple(of: 3) ? tint : RanchTheme.honey)
                        .opacity(min(1, age * 5) * (0.38 + glint * 0.6))
                    if i.isMultiple(of: 4) {
                        var star = Path()
                        for point in 0..<8 {
                            let a = Double(point) * .pi / 4
                            let r = point.isMultiple(of: 2) ? radius : radius * 0.25
                            let p = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r * 1.3)
                            if point == 0 { star.move(to: p) } else { star.addLine(to: p) }
                        }
                        star.closeSubpath()
                        context.fill(star, with: .color(color))
                    } else {
                        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                            width: radius * 2, height: radius * 2)), with: .color(color))
                    }
                }
            }
        }
    }
}
