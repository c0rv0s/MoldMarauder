import SwiftUI

struct RanchPanelView: View {
    let library: RanchLibrary
    let store: RanchStore
    let panel: RanchPanel
    var player: TrailPoint? = nil
    var careRow: String? = nil
    var nurseryRecipe: MoldKind? = nil
    let visitTrough: () -> Void
    let walkHome: () -> Void
    let fly: (Habitat) -> Bool
    let openShop: () -> Void
    let openSettingsDestination: (SettingsDestination) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("ranch.music") private var music = true
    @AppStorage("ranch.effects") private var effects = true
    @State private var showingPipHelp = false
    @State private var selectedKind: MoldKind?
    @State private var query = ""
    @State private var newPairings: Set<MoldKind> = []
    private var game: RanchGame { library.game }
    private var accent: Color { panel.menuAccent }

    var body: some View {
        VStack(spacing: 0) {
            if showingPipHelp {
                PipHelp(offlineEarnings: game.offlineEarningsDescription) { showingPipHelp = false }
            } else {
                RanchMenuHeader(title: title, subtitle: subtitle, icon: panel.menuIcon, accent: accent, vista: vista) {
                    dismiss()
                }
                .padding(.horizontal, 17)
                .padding(.top, 17)
                .padding(.bottom, 12)
                panelRabbit
                panelContent
            }
        }
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(RanchTheme.cream)
        .background { RanchMenuBackdrop(accent: accent) }
        .tint(RanchTheme.mint)
        .fullScreenCover(item: $selectedKind) { kind in
            MoldGuideViewer(kind: kind, game: game) { selectedKind = nil }
        }
    }

    private var vista: String? {
        guard panel == .care || panel == .journal else { return nil }
        return TrailSite.field(game.state.habitat).vistaName
    }

    @ViewBuilder private var panelRabbit: some View {
        if let step = game.rabbitStep, panel == .care || panel == .nursery {
            Group {
                if step == .farewell {
                    RabbitCard(text:step.line(game,panel:panel),reply:String(localized: "Thanks, Pip!")) { game.finishRabbitWalkthrough() }
                } else {
                    RabbitCard(text:step.line(game,panel:panel))
                }
            }
            .padding(.horizontal,19).padding(.bottom,10)
        }
    }

    private var panelContent: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    switch panel {
                    case .care: care
                    case .nursery: nursery
                    case .guide: guide
                    case .workshop: workshop
                    case .journal: journal
                    case .map: map
                    case .settings: settings
                    case .shop: RanchShop(library: library, store: store)
                    }
                }
                .padding(.horizontal, 19)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                let recipe = panel == .nursery ? nurseryRecipe.map(recipeID) : nil
                if let row = (panel == .care ? careRow : nil) ?? guideRow ?? recipe { scroll.scrollTo(row,anchor:.center) }
            }
            .onChange(of:guideRow) { _, row in
                if let row { scroll.scrollTo(row,anchor:.center) }
            }
            .onChange(of:panel == .nursery ? game.unseenPairings : [],initial:true) { _, kinds in
                guard !kinds.isEmpty else { return }
                newPairings.formUnion(kinds)
                game.acknowledgePairings(kinds)
            }
        }
    }

    private var guideRow: String? {
        guard let step = game.rabbitStep else { return nil }
        if panel == .care {
            switch step {
            case .garden,.lodge,.trough: return step.careBuilding?.rawValue
            case .plant: return "sow"
            case .feed: return game.farm.feed < game.mealSize ? "sow" : "feed"
            default: return nil
            }
        }
        return panel == .nursery && step == .nursery ? "firstEgg" : nil
    }

    private func recipeID(_ kind: MoldKind) -> String {
        kind == .bacteria ? "firstEgg" : "recipe."+String(kind.rawValue)
    }

    private var title: String {
        switch panel {
        case .care: game.state.habitat.trail.ranchName
        case .nursery: String(localized: "Nursery")
        case .guide: String(localized: "Field guide")
        case .workshop: String(localized: "Workshop")
        case .journal: String(localized: "Ranch journal")
        case .map: String(localized: "Planet routes")
        case .settings: String(localized: "Settings")
        case .shop: String(localized: "Ranch shop")
        }
    }

    private var subtitle: String? {
        switch panel {
        case .nursery: String(localized: "\(game.localEggs.count) / \(game.farm.level(.lodge)) eggs incubating")
        case .guide:
            String(localized: "\(game.coreDiscovered) / \(MoldKind.coreCount) core species discovered")
        case .workshop: String(localized: "\(amount(game.state.spores)) spores to spend")
        case .map: String(localized: "\(amount(game.state.spores)) spores · Open routes fly free")
        default: nil
        }
    }

    private var atHome: Bool {
        player.map { game.state.habitat.trail.inPasture($0,level:game.pastureLevel,inset:-1.8) } ?? false
    }

    @ViewBuilder private var care: some View {
        let farm = game.farm
        if !atHome {
            Button(String(localized: "Walk to the ranch")) { walkHome(); dismiss() }.buttonStyle(RanchActionStyle())
        }
        if let id = farm.stray, let mold = game.state.molds.first(where:{ $0.id == id }) {
            caption(farm.inNet ? String(localized: "Bring the runaway home in your net.") : String(localized: "\(mold.kind.entry.name) escaped. Look just beyond the front fence."))
        }
        ForEach(RanchBuilding.allCases) { building in
            let level = farm.level(building)
            let hasLand = game.pastureLevel >= RanchBuilding.requiredPasture(for: level+1)
            let benefit = buildingBenefit(building, level: level)
            row(title:building.name,detail:level == 0 ? building.detail : benefit) { tile(building.icon,color:RanchTheme.mint) } action: {
                if let price = game.buildingPrice(building) {
                    Button(level == 0 ? (price == 0 ? String(localized: "Build") : String(localized: "Build · \(price)")) : String(localized: "Lv \(level+1) · \(price)")) {
                        game.build(building)
                        if game.farm.level(building) > level { dismiss() }
                    }
                        .buttonStyle(RanchActionStyle()).disabled(!atHome || !hasLand || game.state.spores < Double(price))
                } else { Text(String(localized: "Maxed")).font(RanchTheme.body(13)) }
            }.pipHighlight(guideRow == building.rawValue).id(building.rawValue)
        }
        if farm.level(.plot) > 0 {
            let left = max(0,Int(ceil(farm.harvestAt?.timeIntervalSince(game.now) ?? 0)))
            let label = farm.harvestAt == nil ? String(localized: "Sow clover") : left == 0 ? String(localized: "Gather clover") : String(localized: "Growing · \(left)s")
            Button(label) { game.tendGarden() }.buttonStyle(RanchActionStyle(color:RanchTheme.mint)).disabled(!atHome || left>0)
                .pipHighlight(guideRow == "sow").id("sow")
        }
        if farm.level(.trough) > 0 {
            let minutes = Int(ceil(farm.fedUntil.timeIntervalSince(game.now)/60))
            row(title:String(localized: "\(farm.feed) clover in store"),detail:minutes>0 ? String(localized: "Herd fed for \(minutes) more min") : String(localized: "A meal uses \(game.mealSize) clover")) {
                tile(.clover,color:RanchTheme.mint)
            } action: {
                Button(String(localized: "Feed herd")) { game.feedHerd() }.buttonStyle(RanchActionStyle())
                    .disabled(!atHome || minutes>0 || farm.feed < game.mealSize || game.residents.isEmpty)
            }.pipHighlight(guideRow == "feed").id("feed")
        }
        if !game.recentBonds.isEmpty {
            ForEach(game.recentBonds.keys.sorted { $0.rawValue < $1.rawValue },id:\.self) { kind in
                let level = game.recentBonds[kind] ?? 0
                caption(String(localized: "♥ \(kind.entry.name) · Bond \(level)"))
            }
        }
        pastureExpansion.id("pasture")
        if let next = game.nextPlanet { caption(String(localized: "Next flight to \(next.trail.name) · \(game.routeStatus(next))")) }
    }

    private func buildingBenefit(_ building: RanchBuilding, level: Int) -> String {
        let next = min(level+1, RanchBuilding.maxLevel)
        func output(_ current: Int, _ upgraded: Int) -> String {
            current == upgraded ? current.formatted() : "\(current.formatted()) → \(upgraded.formatted())"
        }
        let benefit: String = switch building {
        case .plot: String(localized: "Clover per harvest · \(output(Homestead.cropYield(at:level), Homestead.cropYield(at:next)))")
        case .trough: String(localized: "Minutes per meal · \(output(Homestead.mealMinutes(at:level), Homestead.mealMinutes(at:next)))")
        case .lodge: String(localized: "Egg spaces · \(output(level, next))")
        }
        if game.pastureLevel < RanchBuilding.requiredPasture(for: next) {
            return benefit + "\n" + String(localized: "Expand the fence first.")
        }
        return benefit
    }

    @ViewBuilder private var nursery: some View {
        if !game.farm.isTended(at:game.now) {
            caption(String(localized: "Build a sleeping lodge and feed the herd at the trough to start a brood."))
        }
        if !atHome { Button(String(localized: "Walk to the nursery")) { walkHome(); dismiss() }.buttonStyle(RanchActionStyle()) }

        if !game.localEggs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    heading(String(localized: "Incubating"))
                    Spacer()
                    Button(action: openShop) {
                        HStack(spacing: 5) {
                            RanchIcon.diamond.label(game.state.diamonds.formatted(), size: 17)
                            Image(systemName: "plus.circle.fill")
                        }
                        .font(RanchTheme.body(13, weight: .heavy))
                        .foregroundStyle(RanchTheme.honey)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Buy more diamonds")
                    .accessibilityValue("\(game.state.diamonds) diamonds")
                }
                ForEach(game.localEggs) { egg in
                    incubationRow(egg)
                }
            }
            .padding(13)
            .ranchMenuCard(accent, highlighted: true)
        }
        VStack(alignment: .leading, spacing: 4) {
            heading(String(localized: "Breeding recipes"))
            caption(String(localized: "Each hatchling can be paired right away. Catch wild species before breeding them."))
        }
        .padding(.top, 3)
        let sorted = game.nurseryRecipes(highlighting:newPairings)
        let hungryWithSpace = game.herdHungry && game.localEggs.count < game.farm.level(.lodge)
        ForEach(sorted, id: \.kind) { entry in
            let parentsReady = game.availableParents(for: entry.kind)
            let known = game.state.discovered.contains(entry.kind)
            let name = known ? entry.name : String(localized: "Mystery mold")
            let names = entry.parents.map { parent in
                game.state.discovered.contains(parent) ? parent.entry.shortName : "?"
            }
            let parents = names.joined(separator: " + ")
            let time = incubationDuration(game.incubationTime(for: entry.kind))
            let detail = parentsReady ? "\(parents) · \(time)" : parents
            let isNew = parentsReady && newPairings.contains(entry.kind)
            row(title:name,detail:detail,highlighted:isNew) {
                MoldBadge(kind: entry.kind, size: 44, locked: !known)
            } action: {
                if !parentsReady && game.canTransferParents(for:entry.kind) {
                    Button(String(localized: "Bring parents")) { game.transferParents(for:entry.kind) }
                        .buttonStyle(RanchActionStyle()).disabled(!atHome)
                } else if parentsReady && hungryWithSpace && game.state.spores >= game.breedingPrice(entry.kind) {
                    Button(String(localized: "Feed herd"),action:visitTrough)
                        .buttonStyle(RanchActionStyle(color:RanchTheme.mint))
                } else {
                    Button {
                        game.incubate(entry.kind)
                        RanchSound.shared.play(.confirm)
                    } label: {
                        if parentsReady {
                            RanchIcon.spores.label(amount(game.breedingPrice(entry.kind)))
                        } else {
                            RanchIcon.lock.view()
                        }
                    }
                    .buttonStyle(RanchActionStyle(color: RanchTheme.pink))
                    .disabled(!atHome || !game.canIncubate(entry.kind))
                    .accessibilityLabel(parentsReady ? String(localized: "Incubate \(name) for \(amount(game.breedingPrice(entry.kind))) spores") : String(localized: "Required parents missing from this ranch"))
                }
            }.pipHighlight(guideRow == "firstEgg" && entry.kind == .bacteria)
                .id(recipeID(entry.kind))
        }
        heading(String(localized: "Adopt a starter"))
            .padding(.top, 8)
        ForEach(MoldKind.starters.filter { game.state.discovered.contains($0) }) { kind in
            let price = game.adoptionPrice(kind)
            row(title: kind.entry.name, detail: String(localized: "Add a hatchling to your ranch")) {
                MoldBadge(kind: kind, size: 43)
            } action: {
                Button { game.adopt(kind) } label: { RanchIcon.spores.label("\(price)") }
                    .buttonStyle(RanchActionStyle(color: RanchTheme.pink))
                    .disabled(!atHome || game.state.spores < Double(price))
                    .accessibilityLabel(String(localized: "Adopt \(kind.entry.name) for \(price) spores"))
            }
        }
    }

    private func incubationRow(_ egg: Incubation) -> some View {
        let known = game.state.discovered.contains(egg.kind)
        let name = known ? egg.kind.entry.name : String(localized: "Mystery egg")
        let remaining = max(0, ceil(egg.hatchAt.timeIntervalSince(game.now)))
        let time = Duration.seconds(remaining)
        let price = egg.rushPrice(at: game.now)
        let cost = String(localized: "\(price) diamonds")
        return HStack(spacing: 9) {
            MoldBadge(kind: egg.kind, size: 34, locked: !known)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(RanchTheme.body(14, weight: .bold))
                Text(time.formatted(.time(pattern: remaining >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                    .font(RanchTheme.body(14, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(RanchTheme.honey)
                    .accessibilityLabel(incubationDuration(remaining, width: .wide))
            }
            Spacer(minLength: 0)
            Button {
                if game.rushHatch(egg.id, upTo: price) { RanchSound.shared.play(.confirm) }
            } label: {
                HStack(spacing: 7) {
                    Text("Hatch now")
                    RanchIcon.diamond.label(price.formatted(), size: 16)
                }
            }
            .buttonStyle(RanchActionStyle(color: RanchTheme.pink))
            .disabled(price == 0 || game.state.diamonds < price)
            .accessibilityLabel("Hatch \(name) now for \(cost)")
        }
    }

    private func incubationDuration(_ seconds: TimeInterval, width: Duration.UnitsFormatStyle.UnitWidth = .abbreviated) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: width, maximumUnitCount: 2))
    }

    @ViewBuilder private var guide: some View {
        HStack {
            RanchIcon.search.view(size: 22)
            TextField(String(localized: "Find a mold"), text: $query)
                .font(RanchTheme.body(15))
            if !query.isEmpty {
                Button { query = "" } label: {
                    RanchIcon.close.view(size: 18).frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(RanchMenuPress())
                .accessibilityLabel(String(localized: "Clear search"))
            }
        }
        .padding(.horizontal, 13).frame(minHeight: 49)
        .ranchMenuCard(accent)
        let species = MoldSpecies.fieldGuideOrder.filter {
            query.isEmpty || (game.state.discovered.contains($0.kind) && $0.name.localizedStandardContains(query))
        }
        if species.isEmpty { caption(String(localized: "No molds match “\(query)”.")).padding(.vertical, 10) }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 8)], spacing: 8) {
            ForEach(species, id: \.kind) { entry in
                let known = game.state.discovered.contains(entry.kind)
                Button { selectedKind = entry.kind } label: {
                    VStack(spacing: 3) {
                        ZStack(alignment: .topTrailing) {
                            specimen(kind: entry.kind, known: known)
                            if !known {
                                RanchIcon.lock.view(size: 14)
                                    .padding(2)
                            }
                        }
                        Text(known ? entry.shortName : String(localized: "Unknown"))
                            .font(RanchTheme.body(11, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(known ? RanchTheme.cream : RanchTheme.muted)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .ranchMenuCard(known ? accent : RanchTheme.muted)
                    .contentShape(.rect(cornerRadius: 15))
                }
                .buttonStyle(RanchMenuPress())
                .accessibilityLabel(known ? entry.name : String(localized: "Undiscovered mold"))
            }
        }
    }

    private func specimen(kind: MoldKind, known: Bool) -> some View {
        MoldBadge(kind: kind, size: 51, locked: !known)
            .frame(width: 60, height: 60)
            .background {
                Circle().fill(.radialGradient(colors: [accent.opacity(known ? 0.23 : 0.06), .clear],
                                              center: .center, startRadius: 5, endRadius: 33))
                    .overlay {
                        Circle().strokeBorder(accent.opacity(known ? 0.37 : 0.19),
                                              style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    }
            }
    }

    @ViewBuilder private var pastureExpansion: some View {
        let herd = game.residents.count
        if let capacity = game.pastureCapacity, let price = game.pasturePrice {
            let next = RanchGame.pastureCapacity(at: game.pastureLevel + 1)?.formatted() ?? String(localized: "Unlimited room")
            let space = String(localized: "\(herd) / \(capacity) molds")
            row(title: String(localized: "Expand the fence"), detail: space + " → " + next, tone: RanchTheme.mint) {
                tile(.pasture, color: RanchTheme.mint)
            } action: {
                Button(String(localized: "\(price) spores")) {
                    if game.expandPasture() { dismiss() }
                }
                    .buttonStyle(RanchActionStyle(color: RanchTheme.mint))
                    .disabled(game.state.spores < Double(price))
                    .accessibilityLabel(String(localized: "Expand pasture for \(price) spores"))
            }
        } else {
            row(title: String(localized: "Open pasture"), detail: String(localized: "Herd of \(herd) · Unlimited room"), tone: RanchTheme.mint) {
                tile(.pasture, color: RanchTheme.mint)
            } action: { EmptyView() }
        }
    }

    @ViewBuilder private var workshop: some View {
        pastureExpansion
        row(title: String(localized: "Ranch level \(game.state.level)"), detail: String(localized: "Each level adds 3.5% to herd production."), tone: RanchTheme.honey) {
            tile(.level, color: RanchTheme.honey)
        } action: {
            Button { game.raiseLevel(); RanchSound.shared.play(.confirm) } label: {
                RanchIcon.spores.label(game.levelPrice.formatted(.number.precision(.fractionLength(0))))
            }
            .buttonStyle(RanchActionStyle())
            .disabled(game.state.spores < game.levelPrice)
            .accessibilityLabel(String(localized: "Level up for \(game.levelPrice.formatted(.number.precision(.fractionLength(0)))) spores"))
        }
        heading(String(localized: "Equipment")).padding(.top, 8)
        ForEach(RanchUpgrade.allCases) { item in
            let level = game.upgrade(item)
            let price = game.upgradePrice(item)
            row(title: item.name, detail: item.detail) {
                tile(item.icon, color: RanchTheme.mint)
            } action: {
                Button { game.purchase(item); RanchSound.shared.play(.confirm) } label: {
                    if level == item.maxLevel {
                        Text(String(localized: "Maxed"))
                    } else {
                        RanchIcon.spores.label(price.formatted(.number.precision(.fractionLength(0))))
                    }
                }
                .buttonStyle(RanchActionStyle(color: RanchTheme.mint))
                .disabled(level == item.maxLevel || game.state.spores < price)
                .accessibilityLabel(String(localized: "Upgrade \(item.name), level \(level) of \(item.maxLevel)"))
            }
        }
    }

    @ViewBuilder private var journal: some View {
        if game.finds.visited.contains(game.state.habitat) {
            let home = game.state.habitat
            VStack(alignment:.leading,spacing:5) {
                heading(home.secret.name)
                let area = home.trail.areas[home.secret.area].name
                caption(game.finds.opened.contains(home) ? String(localized: "\(area) · Spore cache gathered") : String(localized: "\(area) · Spore cache waiting"))
            }
            .padding(13).frame(maxWidth:.infinity,alignment:.leading).ranchMenuCard(accent)
        }
        if game.riftJourney.bonusPercent > 0 || game.riftJourney.challenge {
            VStack(alignment: .leading, spacing: 5) {
                if game.riftJourney.challenge { heading(String(localized: "Challenge Mode")) }
                caption(String(localized: "\(game.riftJourney.released.count)/\(RiftJourney.guardianCount) Guardians · +\(game.riftJourney.bonusPercent)% spore production"))
            }
            .padding(13).frame(maxWidth: .infinity, alignment: .leading).ranchMenuCard(accent)
        }
        if let chapter = game.chapter {
            journalPage(chapter)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                heading(String(localized: "The Mold King is free"))
                caption(String(localized: "The Hollow is open. Return through the Rift to visit the King or begin Challenge Mode."))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .ranchMenuCard(accent, highlighted: true)
        }
        if game.state.chapter > 0 {
            heading(String(localized: "Earlier entries")).padding(.top, 8)
            ForEach(Array(RanchChapter.chapters.prefix(game.state.chapter).enumerated()).reversed(), id: \.offset) { _, chapter in
                DisclosureGroup {
                    caption(chapter.text).padding(.top, 7)
                } label: {
                    Text(chapter.title).font(RanchTheme.body(14, weight: .bold))
                }
                .padding(13)
                .ranchMenuCard(accent)
            }
        }
        heading(String(localized: "Ranch records")).padding(.top, 8)
        VStack(alignment: .leading, spacing: 8) {
            RanchIcon.net.label(String(localized: "\(game.expedition.catches.formatted()) wild molds caught"))
            RanchIcon.trailMarker.label(String(localized: "\(game.expedition.notes.count.formatted()) trail markers read"))
            RanchIcon.broods.label(String(localized: "\((game.state.homesteads ?? [:]).values.reduce(0) { $0+$1.broods }) broods raised"))
            RanchIcon.worm.label(String(localized: "\(game.state.wormsCleared.formatted()) worms repelled"))
            RanchIcon.faerie.label(String(localized: "\(game.state.faeries.formatted()) faeries caught"))
        }
        .font(RanchTheme.body(13))
        .foregroundStyle(RanchTheme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .ranchMenuCard(accent)
    }

    private func journalPage(_ chapter: RanchChapter) -> some View {
        let (count, goal) = game.chapterProgress
        let ink = Color(pigment(0x382528))
        let rule = Color(pigment(0x8F6044))
        return VStack(alignment: .leading, spacing: 11) {
            Text(chapter.title)
                .font(.system(.title2, design: .serif, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
            Text(chapter.text)
                .font(.system(.body, design: .serif))
                .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(rule.opacity(0.38)).frame(height: 1)
                .accessibilityHidden(true)
            Text(chapter.objective).font(.subheadline.bold())
            ProgressView(value: Double(min(count, goal)), total: Double(goal))
                .tint(rule)
                .environment(\.colorScheme, .light)
            HStack(spacing: 10) {
                Text("\(min(count, goal)) of \(goal)  ·  Reward \(amount(chapter.reward)) spores + 2 diamonds")
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(String(localized: "Claim")) {
                    game.claimChapter()
                    RanchSound.shared.play(.confirm)
                }
                .buttonStyle(RanchActionStyle())
                .disabled(!game.canClaim)
            }
        }
        .foregroundStyle(ink)
        .padding(.vertical, 17)
        .padding(.leading, 21)
        .padding(.trailing, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 13)
                .fill(.linearGradient(colors: [RanchTheme.cream, Color(pigment(0xE8C599))],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(alignment: .leading) {
            Capsule().fill(rule.opacity(0.46)).frame(width: 1)
                .padding(.leading, 10).padding(.vertical, 10)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    @ViewBuilder private var map: some View {
        ForEach(Habitat.flightChart) { habitat in
            let here = habitat == game.state.habitat
            let known = game.isUnlocked(habitat)
            let next = habitat == game.nextPlanet

            let detail = here ? String(localized: "Your current planet") : (next ? game.routeStatus(habitat) : habitat.detail)
            let tone = Color(pigment(habitat.planetColors.blossom))
            row(title: habitat.trail.name, detail: detail, tone: tone, highlighted: here) {
                tile(habitat.icon, color: tone)
            } action: {
                if known || next {
                    Button(here ? String(localized: "Here") : (known ? String(localized: "Fly") : String(localized: "Launch"))) {
                        if fly(habitat) { dismiss() }
                    }
                    .buttonStyle(RanchActionStyle(color:RanchTheme.mint))
                    .disabled(here || !game.routeReady(habitat))
                    .pipHighlight(next && game.routeReady(habitat))
                    .accessibilityLabel(here ? String(localized: "Current planet") : String(localized: "Fly to \(habitat.trail.name)"))
                } else {
                    RanchIcon.lock.view()
                        .accessibilityRepresentation { Text(String(localized: "Reach the previous planet first")) }
                }
            }
        }
    }

    @ViewBuilder private var settings: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $music) {
                Label("Habitat music", systemImage: "music.note").labelStyle(.titleAndIcon)
            }
            Divider().overlay(accent.opacity(0.12))
            Toggle(isOn: $effects) {
                Label("Sound effects", systemImage: "speaker.wave.2.fill").labelStyle(.titleAndIcon)
            }
        }
        .toggleStyle(RanchSwitchStyle())
        .font(RanchTheme.body(16, weight: .bold))
        .padding(14)
        .ranchMenuCard(accent)
        if !game.rabbit.finished {
            Button(String(localized: "Finish Pip’s walkthrough")) { game.finishRabbitWalkthrough() }
                .buttonStyle(RanchActionStyle(color:RanchTheme.muted))
        }
        VStack(spacing:0) {
            settingsLink(String(localized: "Pip’s help"),icon:.guide) { showingPipHelp = true }
            Divider()
            settingsLink(String(localized: "Edit keeper"),icon:.keeper) { openSettingsDestination(.keeper) }
            Divider()
            settingsLink(String(localized: "Saved games"),icon:.saves) { openSettingsDestination(.saves) }
        }
        .ranchMenuCard(accent)
    }

    private func settingsLink(_ title: String, icon: RanchIcon, action: @escaping () -> Void) -> some View {
        Button(action:action) {
            HStack {
                icon.label(title, size: 25)
                Spacer()
                RanchIcon.next.view(size: 18)
            }
            .font(RanchTheme.body(16)).padding(14).contentShape(.rect)
        }
        .buttonStyle(RanchMenuPress())
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(.headline, design: .serif, weight: .heavy))
            .foregroundStyle(accent)
            .accessibilityAddTraits(.isHeader)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(RanchTheme.body(13))
            .foregroundStyle(RanchTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ icon: RanchIcon, color: Color) -> some View {
        icon.view(size: 35)
            .frame(width: 46, height: 46)
            .background {
                RoundedRectangle(cornerRadius: 11)
                    .fill(.linearGradient(colors: [color.opacity(0.2), RanchTheme.base.opacity(0.68)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(color.opacity(0.25)) }
            }
    }

    private func row<Icon: View, Action: View>(title: String, detail: String, tone: Color? = nil, highlighted: Bool = false,
                                                @ViewBuilder icon: () -> Icon,
                                                @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 10) {
            icon()
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(RanchTheme.title(15))
                caption(detail)
            }
            Spacer(minLength: 2)
            action()
        }
        .padding(10)
        .ranchMenuCard(tone ?? accent, highlighted: highlighted)
    }
}
