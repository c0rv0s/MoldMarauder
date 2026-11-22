import Accessibility
import SwiftUI

@main
struct MoldMarauderApp: App {
    @State private var library = RanchLibrary()

    var body: some Scene {
        WindowGroup { RanchSession(library: library) }
    }
}

private struct RanchSession: View {
    let library: RanchLibrary
    @State private var choosingSave = false
    @State private var store = RanchStore()

    var body: some View {
        RanchHome(library: library, store: store, choosingSave: choosingSave) { choosingSave = true }
            .id(library.game.saveKey)
            .sheet(isPresented: $choosingSave) {
                RanchSavePicker(library: library)
                    .presentationDragIndicator(.visible)
                    .presentationBackground(RanchTheme.base)
            }
            .task { await store.listen(in: library) }
    }
}

enum RanchTheme {
    static let base = Color(pigment(0x191629))
    static let panel = Color(pigment(0x252036))
    static let raised = Color(pigment(0x322A46))
    static let line = Color(pigment(0x493D60))
    static let cream = Color(pigment(0xFFF1DA))
    static let muted = Color(pigment(0xBEB1D5))
    static let honey = Color(pigment(0xFFD58F))
    static let mint = Color(pigment(0xB1E7C5))
    static let pink = Color(pigment(0xFFB3CC))

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .rounded) }
    static func body(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

enum RanchPanel: String, Identifiable {
    case care, nursery, guide, workshop, journal, map, settings, shop
    var id: Self { self }
}

enum SettingsDestination { case keeper, saves }

struct RanchHome: View {
    let library: RanchLibrary
    let store: RanchStore
    let choosingSave: Bool
    let showSaves: () -> Void
    private var game: RanchGame { library.game }
    @State private var controls = TrailControls()
    @State private var panel: RanchPanel?
    @State private var settingsDestination: SettingsDestination?
    @State private var visitingTrough = false
    @State private var editingKeeper = false
    @State private var packOpen = false
    @State private var indicatedRayCharge: Date?
    @State private var rayFlashing = false
    @State private var achievementChapter: Int?
    @State private var openedPod: FaeriePod?
    @State private var dismissingNurseryForStarfall = false
    @State private var crossingRift = false
    @State private var riftFade = 0.0
    private var presentedPod: FaeriePod? {
        if let openedPod { return openedPod }
        guard let pod = game.state.pendingFaeriePod, controls.fallingPod != pod.id else { return nil }
        return pod
    }
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("ranch.music") private var music = true

    var body: some View {
        Group {
            if game.state.keeper == nil {
                KeeperEditor(initial: KeeperAppearance(), library: library, store: store, firstVisit: true, showSaves: showSaves) { look in
                    game.saveKeeper(look)
                }
                .onAppear { RanchSound.shared.updateMusic(for: game.state.habitat, enabled: false) }
            } else if game.isInHollow {
                HollowJourneyView(game: game) {
                    controls.spawnAtRift = true
                    game.leaveHollow()
                }
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { game.save() }
                    updateMusic()
                }
            } else {
                trail
                    .fullScreenCover(isPresented: $editingKeeper) {
                        KeeperEditor(initial: game.keeperLook, library: library, store: store, firstVisit: false) { look in
                            game.saveKeeper(look)
                            editingKeeper = false
                        }
                    }
            }
        }
        .overlay {
            if crossingRift {
                Color(pigment(0x211039))
                    .ignoresSafeArea()
                    .opacity(riftFade)
                    .accessibilityHidden(true)
            }
        }
        .task(id: crossingRift) {
            guard crossingRift else { return }
            if !reduceMotion {
                RanchSound.shared.play(.lore)
                withAnimation(.easeIn(duration: 0.38)) { riftFade = 1 }
                do { try await Task.sleep(for: .milliseconds(390)) }
                catch { return }
            }
            if game.enterRift(), !game.isInHollow { controls.world?.sync() }
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.48)) { riftFade = 0 }
                do { try await Task.sleep(for: .milliseconds(490)) }
                catch { return }
            }
            crossingRift = false
        }
    }

    private var trail: some View {
        ZStack {
            RanchSurface(game: game, controls: controls, site: game.site, active: trailActive, starfall: showingStarfall) { panel = $0 }
                .ignoresSafeArea()
                .allowsHitTesting(!riftModal)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Playable planet surface"))
                .accessibilityValue(String(localized: "Zoom \(controls.zoomPercent) percent"))
                .accessibilityAction(named: Text(String(localized: "Zoom in"))) { controls.adjustZoom(by:1.25) }
                .accessibilityAction(named: Text(String(localized: "Zoom out"))) { controls.adjustZoom(by:0.8) }
                .accessibilityAction(named: Text(String(localized: "Walk forward"))) { controls.stepForward() }
                .accessibilityAction(named: Text(String(localized: "Interact with what’s nearby"))) { controls.interact() }
                .accessibilityHidden(packOpen || controls.gateOffer != nil || controls.fainting || controls.hideaway != nil || riftModal)
            shade.ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 0) {
                header
                if trailActive && !controls.inFlight && !controls.fainting && controls.sentryInteraction == nil {
                    wormAlert
                    newPairingButton
                }
                if canShowAchievement, achievementChapter == game.state.chapter, let chapter = game.chapter {
                    achievementBanner(chapter)
                        .padding(.top, 8)
                        .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
                }
                if let destination = visibleReadyDestination, game.rabbitTip != .ship {
                    shipButton(destination)
                }
                Spacer(minLength: 0)
                if let notice = visibleNotice {
                    toast(notice.text)
                        .accessibilityAddTraits(.isStaticText)
                        .padding(.bottom,5)
                        .allowsHitTesting(false)
                }
                if let message = game.message {
                    toast(message)
                        .padding(.bottom, 9)
                        .allowsHitTesting(false)
                }
                if scenePhase == .active && !choosingSave && !editingKeeper && !controls.inFlight && !controls.fainting && panel == nil && controls.sentryInteraction == nil && controls.note == nil && controls.gateOffer == nil && controls.hideaway == nil && !packOpen && !riftModal {
                    rabbitConversation.padding(.bottom,8)
                }
                if controls.atSecretDoor && controls.sentryInteraction == nil {
                    Button(String(localized: "Step inside")) { controls.enterHideaway() }
                        .buttonStyle(RanchActionStyle(color:RanchTheme.mint)).padding(.bottom,7)
                }
                if let action = controls.sentryInteraction { sentryActions(action) } else { footer }
            }
            .padding(.horizontal, 14)
            .padding(.top, 7)
            .padding(.bottom, 9)
            .opacity(controls.inFlight || presentedPod != nil || showingStarfall || controls.riftCinematic ? 0 : 1)
            .allowsHitTesting(!packOpen && !controls.inFlight && !controls.fainting && controls.gateOffer == nil && controls.hideaway == nil && !riftModal)
            .accessibilityHidden(packOpen || controls.inFlight || controls.fainting || controls.gateOffer != nil || controls.hideaway != nil || riftModal)
            if controls.inFlight {
                VStack { Spacer(); toast(String(localized: "Flying to \(game.state.habitat.trail.name)")).padding(.bottom,24) }
                    .allowsHitTesting(false)
            }
            if packOpen {
                ZStack(alignment: .bottomTrailing) {
                    Button { packOpen = false } label: {
                        Color.black.opacity(0.33).ignoresSafeArea()
                    }
                    .buttonStyle(.plain)
                    .accessibilityHidden(true)
                    RanchFieldPack(rewardReady: game.canClaim, close: { packOpen = false }) { destination in
                        packOpen = false
                        controls.careRow = nil
                        panel = destination
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                }
            }
            if let note = controls.note { loreCard(note) }
            if let offer = controls.gateOffer {
                gateCard(offer)
            }
            if let offer = controls.riftOffer {
                RiftOfferCard(game: game, offer: offer, cancel: { controls.riftOffer = nil }) {
                    controls.riftOffer = nil
                    switch offer {
                    case .prison(let index): controls.world?.releaseGuardian(index)
                    case .portal: crossingRift = true
                    }
                }
            }
            if game.riftJourney.pendingVision && !controls.riftCinematic {
                RiftVision(journey: game.riftJourney, dismiss: game.acknowledgeRiftVision)
            }
            if let home = controls.hideaway {
                HideawayScreen(home:home,game:game) { game.leaveSecret(); controls.hideaway = nil }
            }
            Color.black.ignoresSafeArea()
                .opacity(controls.blackout ? 1 : 0)
                .animation(.easeInOut(duration:0.34),value:controls.blackout)
                .allowsHitTesting(controls.fainting)
                .accessibilityHidden(true)
        }
        .accessibilityHidden(presentedPod != nil)
        .allowsHitTesting(presentedPod == nil && controls.fallingPod == nil)
        .overlay {
            if let pod = presentedPod {
                FaeriePodReveal(pod:pod, opened:openedPod != nil) {
                    if game.openFaeriePod(pod.id) { openedPod = pod }
                } dismiss: {
                    openedPod = nil
                }
                .id(pod.id)
            }
        }
        .background(RanchTheme.base)
        .foregroundStyle(RanchTheme.cream)
        .allowsHitTesting(!showingStarfall)
        .accessibilityHidden(showingStarfall)
        .overlay {
            if showingStarfall { StarfallOverlay() }
        }
        .modifier(DiscoveryPresentation(game: game, discovery: trailDiscovery))
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: achievementChapter)
        .onChange(of: visibleReadyDestination, initial: true) { _, destination in
            guard let destination, game.markFlightAnnounced(destination) else { return }
            RanchSound.shared.play(.confirm)
            AccessibilityNotification.Announcement(shipReadyTitle(destination)).post()
        }
        .onChange(of: canShowAchievement && visibleNotice == nil && game.message == nil && game.needsPastureTip, initial: true) { _, show in
            guard show else { return }
            game.showPastureTip()
            if let message = game.message { AccessibilityNotification.Announcement(message).post() }
        }
        .onChange(of: pendingAchievement, initial: true) { _, index in
            guard let index, let chapter = game.chapter else { return }
            achievementChapter = index
            game.markChapterAnnounced(index)
            RanchSound.shared.play(.lore)
            let label = String(localized: "Achievement complete")
            AccessibilityNotification.Announcement("\(label). \(chapter.title)").post()
        }
        .task(id: achievementChapter) {
            guard achievementChapter != nil else { return }
            do { try await Task.sleep(for: .seconds(8)) }
            catch { return }
            achievementChapter = nil
        }
        .task(id:usableRayCharge) {
            rayFlashing = false
            guard let charge = usableRayCharge, charge != indicatedRayCharge else { return }
            indicatedRayCharge = charge
            rayFlashing = true
            RanchSound.shared.play(.confirm)
            AccessibilityNotification.Announcement(String(localized: "Death Ray ready")).post()
            do { try await Task.sleep(for:.milliseconds(750)) } catch { return }
            rayFlashing = false
        }
        .task(id:visibleNotice?.id) {
            guard let notice = visibleNotice else { return }
            AccessibilityNotification.Announcement(notice.text).post()
            do { try await Task.sleep(for:.seconds(6)) } catch { return }
            game.acknowledgeNotice(notice.id)
        }
        .sheet(item:$panel,onDismiss:{
            dismissingNurseryForStarfall = false
            if visitingTrough { visitingTrough = false; controls.walkToTrough() }
            let destination = settingsDestination
            settingsDestination = nil
            switch destination {
            case .keeper: editingKeeper = true
            case .saves: showSaves()
            case nil: break
            }
        }) { selected in
            RanchPanelView(library: library, store: store, panel: selected, player: controls.playerPosition, careRow: controls.careRow, nurseryRecipe: controls.nurseryRecipe, visitTrough: { visitingTrough = true; panel = nil }, walkHome: controls.walkHome, fly: controls.fly, openShop: { panel = .shop }) { destination in
                settingsDestination = destination
                panel = nil
            }
                .modifier(DiscoveryPresentation(game: game, discovery: selected == .nursery ? game.nextDiscovery : nil, inNursery: true) {
                    if selected == .nursery {
                        dismissingNurseryForStarfall = true
                        panel = nil
                    }
                })
                .interactiveDismissDisabled(selected == .nursery && game.nextDiscovery != nil)
                .presentationDragIndicator(.visible)
                .presentationBackground(RanchTheme.base)
        }
        .task(id: scenePhase == .active && !choosingSave) {
            guard scenePhase == .active && !choosingSave else { return }
            let game = game
            game.resume()
            while !Task.isCancelled {
                game.tick(encountersActive: trailActive && !controls.inFlight && !controls.fainting)
                do { try await Task.sleep(for: .milliseconds(500)) }
                catch { break }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase != .active { game.save() }
            updateMusic()
        }
        .onChange(of: game.site) { updateMusic() }
        .onChange(of: game.starfallReady, initial: true) { _, ready in
            if ready && controls.hideaway != nil {
                game.leaveSecret()
                controls.hideaway = nil
            }
        }
        .onChange(of: music) { updateMusic() }
    }

    private var riftModal: Bool {
        controls.riftOffer != nil || controls.riftCinematic || game.riftJourney.pendingVision || crossingRift
    }

    private var trailActive: Bool {
        scenePhase == .active && presentedPod == nil && panel == nil && !packOpen && !editingKeeper && !choosingSave
            && controls.note == nil && controls.gateOffer == nil && controls.hideaway == nil && trailDiscovery == nil
            && !showingStarfall && !dismissingNurseryForStarfall && !riftModal
    }

    private var canPresentTrailDiscovery: Bool {
        presentedPod == nil && controls.fallingPod == nil && panel == nil && !packOpen && !editingKeeper && !choosingSave
            && !controls.showingCatch && !controls.inFlight && !controls.fainting && controls.note == nil && controls.gateOffer == nil
            && controls.sentryInteraction == nil && !dismissingNurseryForStarfall && !riftModal
    }

    private var trailDiscovery: MoldDiscovery? { canPresentTrailDiscovery ? game.nextDiscovery : nil }

    private var showingStarfall: Bool {
        scenePhase == .active && canPresentTrailDiscovery && controls.hideaway == nil && game.starfallReady
    }

    @ViewBuilder private var wormAlert: some View {
        let attackers = game.activeWorms.count
        if attackers > 0 {
            Button { controls.engageWorm() } label: {
                RanchIcon.worm.label(String(localized: "Engage · \(attackers)"), size: 20)
                    .font(RanchTheme.body(14, weight: .heavy))
                    .foregroundStyle(RanchTheme.cream)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(RanchTheme.base.opacity(0.88), in: .capsule)
                    .overlay { Capsule().strokeBorder(RanchTheme.pink.opacity(0.7)) }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Target nearest worm"))
            .accessibilityValue(attackers.formatted())
        } else if let seconds = game.wormWarningSeconds {
            let warning = String(localized: "Worms incoming · \(seconds)s")
            count(warning, .worm, RanchTheme.honey, spoken: warning)
                .padding(.top, 5)
                .allowsHitTesting(false)
        }
    }

    private var canShowAchievement: Bool {
        scenePhase == .active && presentedPod == nil && panel == nil && !packOpen && !editingKeeper && !choosingSave
            && !controls.inFlight && !controls.fainting && controls.gateOffer == nil
            && controls.note == nil && controls.hideaway == nil && controls.sentryInteraction == nil
            && game.state.pendingDiscoveries?.first == nil && !riftModal
    }

    private var visibleNotice: RanchNotice? {
        canShowAchievement && controls.fallingPod == nil ? game.state.notices?.first : nil
    }

    @ViewBuilder private var newPairingButton: some View {
        if !game.learningRanch, !game.unseenPairings.isEmpty {
            Button { controls.walkToNursery() } label: {
                RanchIcon.broods.label(String(localized: "New pairing"))
            }
            .accessibilityHint(Text("Walk to the nursery"))
            .font(.footnote.bold())
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(RanchTheme.panel.opacity(0.94))
        }
    }

    private var pendingAchievement: Int? {
        canShowAchievement ? game.unannouncedChapter : nil
    }

    private var visibleReadyDestination: Habitat? {
        guard canShowAchievement, !game.learningRanch, controls.fallingPod == nil, !controls.showingCatch,
              pendingAchievement == nil, achievementChapter != game.state.chapter else { return nil }
        return game.readyDestination
    }

    private func shipReadyTitle(_ destination: Habitat) -> String {
        String(localized: "Ship ready for \(destination.trail.name)")
    }

    private func shipButton(_ destination: Habitat) -> some View {
        Button { controls.walkToShip() } label: {
            HStack(spacing: 8) {
                destination.icon.view(size: 25)
                Text(shipReadyTitle(destination)).font(.subheadline.bold())
                RanchIcon.next.view(size: 15)
            }
            .foregroundStyle(RanchTheme.mint)
            .padding(.horizontal, 13).padding(.vertical, 5)
            .background(RanchTheme.base.opacity(0.92), in: .capsule)
            .overlay { Capsule().strokeBorder(RanchTheme.mint.opacity(0.7)) }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Take me to the ship"))
    }

    private func achievementBanner(_ chapter: RanchChapter) -> some View {
        Button {
            achievementChapter = nil
            panel = .journal
        } label: {
            HStack(spacing: 11) {
                RanchIcon.journal.view(size: 37)
                    .frame(width: 45, height: 45)
                    .background(RanchTheme.honey.opacity(0.15), in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Achievement complete")
                        .font(.system(.footnote, design: .rounded, weight: .heavy))
                        .foregroundStyle(RanchTheme.honey)
                    Text(chapter.title)
                        .font(.system(.headline, design: .serif, weight: .bold))
                }
                Spacer(minLength: 2)
                RanchIcon.next.view(size: 18)
            }
            .padding(10)
            .frame(maxWidth: 335)
            .ranchMenuCard(RanchTheme.honey, highlighted: true)
            .shadow(color: RanchTheme.base.opacity(0.6), radius: 8, y: 4)
            .contentShape(.rect(cornerRadius: 15))
        }
        .buttonStyle(RanchMenuPress())
        .accessibilityHint(Text("Ranch journal"))
    }

    @ViewBuilder private var rabbitConversation: some View {
        if let step = game.rabbitStep {
            switch step {
            case .farewell:
                RabbitCard(text:step.line(game),reply:String(localized: "Thanks, Pip!")) { game.finishRabbitWalkthrough() }
            case .home,.hatching:
                RabbitCard(text:step.line(game))
            default:
                RabbitCard(text:step.line(game),reply:step.reply) { controls.followPip() }
            }
        } else if let tip = game.rabbitTip {
            RabbitTipCard(game:game,tip:tip,reply:tip == .ship ? String(localized: "Take me to the ship") : String(localized: "Got it")) {
                if tip == .ship { controls.followPip() }
            }
        }
    }

    private func updateMusic() {
        let habitat = game.state.habitat
        RanchSound.shared.updateMusic(for: habitat, enabled: music && scenePhase == .active)
    }

    private var shade: some View {
        VStack {
            LinearGradient(colors: [RanchTheme.base.opacity(0.33), RanchTheme.base.opacity(0.17), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 152)
            Spacer()
            LinearGradient(colors: [.clear, RanchTheme.base.opacity(0.25), RanchTheme.base.opacity(0.30)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 170)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                let name = game.state.habitat.trail.name
                Text(name)
                    .font(RanchTheme.title(25))
                    .tracking(-0.55)
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
                    .accessibilityAddTraits(.isHeader)
                if let area = controls.area, area != name {
                    Text(area)
                        .font(RanchTheme.body(12, weight: .bold))
                        .foregroundStyle(RanchTheme.cream.opacity(0.86))
                        .lineLimit(1)
                }
            }
            .shadow(color: RanchTheme.base.opacity(0.70), radius: 4, y: 2)
            .allowsHitTesting(false)
            Spacer(minLength: 1)
            if game.health < RanchGame.maxKeeperHealth || !game.activeWorms.isEmpty {
                count("\(game.health)/\(RanchGame.maxKeeperHealth)", .health, RanchTheme.pink,
                      spoken: String(localized: "Keeper health: \(game.health) of \(RanchGame.maxKeeperHealth)"))
            }
            Button { panel = .shop } label: {
                count(amount(game.state.spores), .spores, RanchTheme.honey,
                      spoken: String(localized: "\(amount(game.state.spores)) spores"), showsAdd: true)
                    .frame(minHeight: 44, alignment: .top)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ranch shop")
            .accessibilityValue("\(amount(game.state.spores)) spores")
        }
    }

    private func count(_ value: String, _ icon: RanchIcon, _ color: Color, spoken: String, showsAdd: Bool = false) -> some View {
        HStack(spacing: 5) {
            icon.label(value, size: 17)
            if showsAdd { Image(systemName: "plus.circle.fill") }
        }
            .font(RanchTheme.body(13, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(RanchTheme.base.opacity(0.77), in: .capsule)
            .accessibilityLabel(spoken)
    }

    private var footer: some View {
        HStack(alignment: .bottom, spacing: 5) {
            icon(String(localized: "Walk to ranch"), .ranch) { controls.walkHome() }
                .pipHighlight(game.rabbitStep == .home)
            if game.netCount > 0 {
                count("\(game.netCount)", .net, RanchTheme.mint, spoken: String(localized: "Molds to bring home: \(game.netCount)"))
            }
            Spacer(minLength: 4)
            HStack(spacing: 7) {
                if game.upgrade(.deathRay) > 0 && !game.activeWorms.isEmpty {
                    deathRayControl
                }
                if game.upgrade(.sentry) > 0 {
                    icon(game.expedition.packedSentries?.isEmpty == false ? String(localized: "Place packed sentry") : String(localized: "Place sentry"), .sentry) {
                        controls.deploy()
                    }
                }
                pack
            }
        }
    }

    private var deathRayControl: some View {
        let seconds = game.deathRaySeconds
        return icon(String(localized: "Fire Death Ray"), .deathRay) { controls.fireDeathRay() }
            .disabled(seconds > 0)
            .opacity(seconds > 0 ? 0.65 : 1)
            .overlay {
                Circle().trim(from:0,to:max(0,1-Double(seconds)/RanchGame.deathRayCooldown))
                    .stroke(RanchTheme.honey.opacity(seconds > 0 ? 0.55 : 1),style:StrokeStyle(lineWidth:2.5,lineCap:.round))
                    .rotationEffect(.degrees(-90)).allowsHitTesting(false)
            }
            .accessibilityValue(seconds > 0 ? Duration.seconds(seconds).formatted(.units(allowed:[.seconds])) : "")
            .shadow(color:rayFlashing ? RanchTheme.honey : .clear,radius:6)
    }

    private var usableRayCharge: Date? {
        guard trailActive, !controls.inFlight, !controls.fainting, controls.sentryInteraction == nil,
              game.upgrade(.deathRay) > 0, !game.activeWorms.isEmpty, game.deathRaySeconds == 0,
              game.state.deathRayReady != .distantPast else { return nil }
        return game.state.deathRayReady
    }

    private func sentryActions(_ action: SentryInteraction) -> some View {
        VStack(spacing:8) {
            if case .place = action {
                Text(controls.placementIssue ?? String(localized: "Tap the ground to position your sentry."))
                    .font(RanchTheme.body(14)).multilineTextAlignment(.center)
            }
            HStack(spacing:12) {
                Button(String(localized: "Cancel")) { controls.closeSentry() }
                    .buttonStyle(RanchActionStyle(color:RanchTheme.muted))
                switch action {
                case .inspect:
                    Button(String(localized: "Pick up sentry")) { controls.pickUpSentry() }.buttonStyle(RanchActionStyle())
                case .place(let id):
                    Button(id == nil ? String(localized: "Place here · \(game.pylonPrice) spores") : String(localized: "Place here")) { controls.confirmPlacement() }
                        .buttonStyle(RanchActionStyle()).disabled(controls.placementIssue != nil)
                }
            }
        }
        .padding(10)
        .background(RanchTheme.base.opacity(0.92),in:.rect(cornerRadius:16))
    }

    private var pack: some View {
        Button { packOpen = true } label: {
            iconFace(.pack)
                .overlay(alignment: .topTrailing) {
                    if game.canClaim {
                        Circle().fill(RanchTheme.honey).frame(width: 8, height: 8).offset(x: -3, y: 3)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(game.canClaim ? String(localized: "Field pack, journal reward ready") : String(localized: "Field pack"))
    }

    private func icon(_ label: String, _ icon: RanchIcon, action: @escaping () -> Void) -> some View {
        Button(action: action) { iconFace(icon) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    private func iconFace(_ icon: RanchIcon) -> some View {
        icon.view(size: 31)
            .frame(width: 45, height: 45)
            .background(RanchTheme.base.opacity(0.77), in: .circle)
            .overlay { Circle().strokeBorder(RanchTheme.cream.opacity(0.22), lineWidth: 1).allowsHitTesting(false) }
            .contentShape(.rect)
    }

    private func toast(_ text: String) -> some View {
        Text(text)
            .font(RanchTheme.body(12, weight: .bold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RanchTheme.base.opacity(0.77), in: .capsule)
    }

    private func gateCard(_ offer: TrailGateOffer) -> some View {
        let affordable = game.state.spores >= Double(offer.cost)
        return ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().accessibilityHidden(true)
            VStack(spacing:18) {
                RanchIcon.pasture.view(size:64).accessibilityHidden(true)
                Text(String(localized: "Open \(offer.name)?"))
                    .font(RanchTheme.title(24)).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                if scenePhase == .active && game.canShowRabbitTip(.trailGate) {
                    RabbitTipCard(game:game,tip:.trailGate)
                }
                if !affordable {
                    Text(String(localized: "You need \(Int(ceil(Double(offer.cost)-game.state.spores))) more spores."))
                        .font(RanchTheme.body(15)).foregroundStyle(RanchTheme.muted)
                }
                HStack(spacing:12) {
                    Button(String(localized: "Cancel")) { controls.gateOffer = nil }
                        .buttonStyle(RanchActionStyle(color:RanchTheme.muted))
                    Button {
                        controls.gateOffer = nil
                        controls.world?.confirmGate(offer)
                    } label: {
                        RanchIcon.spores.label(String(localized: "Spend \(offer.cost) spores"),size:18)
                    }
                    .buttonStyle(RanchActionStyle()).disabled(!affordable)
                }
            }
            .padding(22).frame(maxWidth:340)
            .background(RanchTheme.panel,in:.rect(cornerRadius:21))
            .overlay { RoundedRectangle(cornerRadius:21).strokeBorder(RanchTheme.honey.opacity(0.45),lineWidth:2) }
            .shadow(color:.black.opacity(0.34),radius:12,y:6)
            .padding(.horizontal,20)
            .accessibilityElement(children:.contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { controls.gateOffer = nil }
        }
    }

    private func loreCard(_ note: TrailMarker) -> some View {
        ZStack {
            Color.black.opacity(0.40).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 13) {
                Text(note.title).font(RanchTheme.title(22))
                if controls.noteReward {
                    RanchIcon.spores.label(String(localized: "+\(RanchGame.trailMarkerReward.formatted()) spores"))
                        .font(RanchTheme.body(14)).foregroundStyle(RanchTheme.honey)
                }
                Text(note.passage).font(RanchTheme.body(16)).foregroundStyle(RanchTheme.muted)
                Button(String(localized: "Continue")) { controls.note = nil }
                    .buttonStyle(RanchActionStyle())
            }
            .padding(20)
            .frame(maxWidth: 390, alignment: .leading)
            .ranchCard()
            .padding(23)
            .accessibilityAddTraits(.isModal)
        }
    }
}

func amount(_ number: Double) -> String {
    if number < 10_000 { return number.rounded(.down).formatted(.number.precision(.fractionLength(0))) }
    return number.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
}

extension View {
    func ranchCard() -> some View {
        background(RanchTheme.panel, in: .rect(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(RanchTheme.line, lineWidth: 1).allowsHitTesting(false) }
    }
}

struct RanchActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var color = RanchTheme.honey

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        configuration.label
            .font(RanchTheme.body(13, weight: .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.73)
            .padding(.horizontal, 13)
            .frame(minHeight: 44)
            .foregroundStyle(enabled ? RanchTheme.base : RanchTheme.muted)
            .background {
                shape.fill(RanchTheme.raised)
                    .overlay {
                        if enabled {
                            shape.fill(.linearGradient(colors: [color, color.opacity(0.76)],
                                                       startPoint: .top, endPoint: .bottom))
                        }
                    }
            }
            .overlay {
                shape.strokeBorder((enabled ? RanchTheme.cream : RanchTheme.line).opacity(enabled ? 0.34 : 0.65))
                    .allowsHitTesting(false)
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct MoldBadge: View {
    let kind: MoldKind
    let size: CGFloat
    var locked = false

    private static let portraits: [UIImage?] = {
        let main = UIImage(named:"MoldPortraits.png")?.cgImage
        let hidden = UIImage(named:"SecretPortraits.png")?.cgImage
        let frontier = UIImage(named:"FrontierPortraits.png")?.cgImage
        return MoldKind.allCases.map { kind in
            let atlas: CGImage?, columns: Int, first: Int
            if kind.rawValue >= MoldKind.brineSkater.rawValue {
                (atlas,columns,first) = (frontier,4,MoldKind.brineSkater.rawValue)
            } else if kind.isSecret {
                (atlas,columns,first) = (hidden,4,MoldKind.bellwether.rawValue)
            } else {
                (atlas,columns,first) = (main,10,1)
            }
            guard let atlas else { return nil }
            let side = atlas.width/columns, i = kind.rawValue - first
            let rect = CGRect(x:(i%columns)*side,y:(i/columns)*side,width:side,height:side)
            return atlas.cropping(to:rect).map { UIImage(cgImage:$0) }
        }
    }()

    var body: some View {
        Group {
            if let portrait = Self.portraits.indices.contains(kind.rawValue-1) ? Self.portraits[kind.rawValue-1] : nil {
                if locked {
                    Image(uiImage:portrait).renderingMode(.template).resizable().foregroundStyle(RanchTheme.muted.opacity(0.45))
                } else {
                    Image(uiImage:portrait).resizable()
                }
            } else {
                RanchIcon.mystery.view(size: size)
            }
        }
        .frame(width:size,height:size)
        .accessibilityHidden(true)
    }
}
