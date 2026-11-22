import Foundation
import simd

@main struct RanchCampaign {
    @MainActor static func main() throws {
        let suite = "MoldCampaignChecks."+UUID().uuidString
        let db = UserDefaults(suiteName:suite)!
        defer { db.removePersistentDomain(forName:suite) }
        precondition(MoldKind.allCases.count == 96 && MoldKind.coreCount == 83)
        for kind in MoldKind.allCases { precondition(kind.entry.kind == kind) }
        let guide = MoldSpecies.fieldGuideOrder.map(\.kind)
        precondition(guide.prefix(83).allSatisfy(\.isCore))
        precondition(Array(guide.dropFirst(83).prefix(3)) == [.star, .metaphase, .god])
        precondition(guide.suffix(10).allSatisfy(\.isSecret) && Set(guide) == Set(MoldKind.allCases))

        db.set(try JSONEncoder().encode(RanchSave()),forKey:"ranch.v1")
        db.set(Data(#"{"slots":[{"id":"ranch.save.old","name":"Old"}],"selected":"ranch.save.old"}"#.utf8),forKey:"ranch.saveLibrary.v1")
        db.set(Data([1]),forKey:"ranch.save.old")
        let library = RanchLibrary(defaults:db)
        precondition(library.slots.count == 1 && library.game.population == 2 && library.game.state.spores == 45)
        precondition(db.object(forKey:"ranch.v1")==nil && db.object(forKey:"ranch.save.old")==nil)
        library.newGame()
        precondition(RanchLibrary(defaults:db).game.saveKey == library.game.saveKey)

        try checkKeeperOutfits()
        try checkRetiredReinvestments(db)
        checkPlanetProgression(db)
        checkFlightFeedback(db)
        checkRanchFeedback(db)
        checkNurseryOrder(db)
        try checkGuideAndSecrets(db)
        checkChapterAnnouncements(db)
        checkDiscoveries(db)
        checkStarfall(db)
        checkSporeEconomy(db)
        try checkOfflineUpgrades(db)
        checkProgressionPrices(db)
        try checkNurseryRush(db)
        checkScuffles(db)
        try checkHerdCare(db)
        checkPastureDisplay(db)
        checkWormHunt(db)
        checkLateWavesAndWildDiamonds(db)
        checkFaeriePods(db)
        checkWavesAndConstruction(db)

        let start = Date()
        var seed = RanchSave()
        seed.lastUpdate = start
        let g = RanchGame(defaults:db,now:start,saveKey:"combat",initialState:seed)
        g.endSession()
        g.tick(at:start.addingTimeInterval(25))
        let attacker = g.activeWorms[0]
        precondition(g.health == 3)
        for i in 0..<3 {
            g.tick(at:start.addingTimeInterval(33+Double(i*5)))
            let result = g.biteKeeper(attacker.id)
            precondition(i == 2 ? result == .fainted : result == .hurt)
            precondition(g.biteKeeper(attacker.id) == .missed)
        }
        precondition(g.health == 3 && g.activeWorms.isEmpty)
        var veteran = seed
        veteran.level = 14
        veteran.keeperHealth = 4
        let giant = RanchGame(defaults:db,now:start,saveKey:"legacyHealth",initialState:veteran)
        precondition(giant.health == 3)
        giant.tick(at:start.addingTimeInterval(25))
        let colossal = giant.activeWorms[0]
        precondition(colossal.size == .colossal)
        for (i,remaining) in [2,1,3].enumerated() {
            giant.tick(at:start.addingTimeInterval(33+Double(i*5)))
            precondition(giant.biteKeeper(colossal.id) == (i == 2 ? .fainted : .hurt))
            precondition(giant.health == remaining)
        }
        precondition(giant.activeWorms.isEmpty)
        let nest = Habitat.cave.trail.wildlife[0]
        let before = g.population
        precondition(g.catchMold(nest) && g.population == before && !g.catchMold(nest))
        g.deliverCatch()
        precondition(g.population == before+1 && g.farm.delivered == 1)
        g.travel(to:.forest)
        precondition(g.state.habitat == .cave)

        var care = RanchSave()
        care.spores = 280; care.molds.append(RanchMold(kind:.cave))
        care.discovered.insert(.cave)
        let yard = RanchGame(defaults:db,now:start,saveKey:"husbandry",initialState:care)
        yard.endSession()
        for b in RanchBuilding.allCases { yard.build(b) }
        precondition(!yard.canIncubate(.bacteria))
        yard.feedHerd()
        precondition(yard.canIncubate(.bacteria))
        yard.tendGarden(); yard.tendGarden()
        precondition(yard.farm.feed == 4)
        yard.incubate(.bacteria); yard.incubate(.bacteria)
        precondition(yard.localEggs.count == 1)
        yard.tick(at:start.addingTimeInterval(200)); yard.tendGarden()
        precondition(yard.farm.harvests == 1 && yard.farm.broods == 1 && yard.farm.feed == 13)
        yard.tick(at:start.addingTimeInterval(1000))
        precondition(!yard.canIncubate(.bacteria))
        var runaway = yard.state
        var farm = yard.farm
        farm.stray = runaway.molds[0].id
        runaway.homesteads = [.cave:farm]
        let loose = RanchGame(defaults:db,now:yard.now,saveKey:"stray",initialState:runaway)
        let population = loose.population, nestOfStray = loose.strayNest!
        precondition(loose.residents.count+1 == population && loose.catchMold(nestOfStray) && !loose.catchMold(nestOfStray))
        let resumed = RanchGame(defaults:db,now:loose.now,saveKey:"stray")
        precondition(resumed.deliverCatch().map(\.id) == [farm.stray!])
        precondition(resumed.deliverCatch().isEmpty)
        precondition(resumed.population == population && resumed.residents.count == population && resumed.strayNest == nil)
        var bag = RanchSave()
        bag.expedition = ExpeditionSave()
        bag.expedition?.net = [.sad,.astronaut,.sad,.disaffected]
        let batch = RanchGame(defaults:db,now:start,saveKey:"backpack",initialState:bag)
        let drops = batch.deliverCatch()
        precondition(drops.map(\.kind) == bag.expedition?.net && Set(drops.map(\.id)).count == 4)
        precondition(batch.residents.suffix(4).map(\.id) == drops.map(\.id) && batch.deliverCatch().isEmpty)
        checkRiftJourney(db, start: start)

        try trailChecks(db:db,now:start)
        for pace in [2,3] { try campaign(db:db,minutesPerCatch:pace) }
    }

    @MainActor static func checkKeeperOutfits() throws {
        let suite = "KeeperOutfitChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let library = RanchLibrary(defaults: defaults)
        let first = library.slots[0]
        let legacy = Data(#"{"skin":"umber","hair":"plum","cut":"bun","jacket":"berry"}"#.utf8)
        var look = try JSONDecoder().decode(KeeperAppearance.self, from: legacy)
        precondition(look.outfit == nil && look.jacket == .berry)
        let retired = Data(#"{"skin":"umber","hair":"plum","cut":"bun","jacket":"berry","outfit":"crystalSeeker"}"#.utf8)
        let retiredLook = try JSONDecoder().decode(KeeperAppearance.self, from: retired)
        precondition(retiredLook == look)
        let previous = Data(#"{"skin":"umber","hair":"plum","cut":"bun","jacket":"berry","outfit":"lanternMoth"}"#.utf8)
        let previousLook = try JSONDecoder().decode(KeeperAppearance.self, from: previous)
        precondition(previousLook.outfit == .banana)
        library.game.ownedOutfits = [.banana]
        look.outfit = .banana
        library.game.saveKeeper(look)
        library.newGame()
        precondition(library.game.keeperLook.outfit == nil && library.game.ownedOutfits.contains(.banana))
        precondition(library.open(first) && library.game.keeperLook == look)
        library.game.ownedOutfits = []
        precondition(library.game.keeperLook.outfit == nil && library.game.keeperLook.jacket == .berry)
        library.game.ownedOutfits = [.banana]
        precondition(library.game.keeperLook == look)
    }

    @MainActor static func checkRetiredReinvestments(_ db: UserDefaults) throws {
        let now = Date()
        var seed = RanchSave()
        seed.lastUpdate = now
        seed.diamonds = 7
        seed.discovered.insert(.invisible)
        seed.rabbit = RabbitProgress(walked: true, finished: true)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(seed)) as! [String: Any]
        json["reinvestments"] = 2
        json["rabbit"] = ["walked": true, "settled": false, "paired": false, "finished": true, "tips": ["reinvest", "worm"]]

        for (crystals, expected) in [(11, 3), (3, 0)] {
            json["crystals"] = crystals
            let key = "retired-reinvestments-\(crystals)"
            db.set(try JSONSerialization.data(withJSONObject: json), forKey: key)
            let game = RanchGame(defaults: db, now: now, saveKey: key)
            precondition(game.state.diamonds == 17 && game.state.crystals == expected)
            precondition(game.state.discovered.contains(.invisible) && game.rabbit.walked && game.rabbit.tips == [.worm])
            precondition(game.income == game.state.molds.reduce(0) { $0 + game.production(of: $1.kind) })

            let reloaded = RanchGame(defaults: db, now: now, saveKey: key)
            precondition(reloaded.state.diamonds == 17 && reloaded.state.crystals == expected)
        }
    }

    @MainActor static func checkDiscoveries(_ db: UserDefaults) {
        let start = Date()
        var seed = RanchSave()
        seed.diamonds = 4
        let ready = start.addingTimeInterval(12)
        seed.eggs = [.cave, .bacteria, .bacteria, .sad].map { Incubation(kind: $0, hatchAt: ready) }
        let game = RanchGame(defaults: db, now: start, saveKey: "discoveries", initialState: seed)
        let cave = Habitat.cave.trail.wildlife.first { $0.area == 0 && $0.kind == .cave }!
        let caught = MoldDiscovery(kind: .cave, source: .caught)
        let hatch = MoldDiscovery(kind: .bacteria, source: .hatched)
        precondition(game.state.pendingDiscoveries?.first == nil)
        precondition(game.catchMold(cave) && game.state.pendingDiscoveries == [caught])
        precondition(game.state.discovered == [.slime, .cave] && game.coreDiscovered == 2)
        precondition(game.netCount == 1 && game.population == seed.molds.count && game.farm.delivered == 0)
        precondition(game.state.diamonds == seed.diamonds + 1 && game.state.crystals == seed.crystals + 1)
        precondition(!game.catchMold(cave))
        game.acknowledgeDiscovery(caught)
        precondition(game.rushHatch(seed.eggs[1].id, upTo: 1))
        precondition(game.state.discovered.contains(.bacteria) && !game.state.discovered.contains(.sad))
        let resumed = RanchGame(defaults: db, now: ready, saveKey: game.saveKey)
        let sad = MoldDiscovery(kind: .sad, source: .hatched)
        precondition(resumed.state.pendingDiscoveries == [hatch, sad])
        precondition(resumed.coreDiscovered == 4 && resumed.netCount == 1 && resumed.state.habitat == .cave)
        let rewards = (resumed.state.diamonds, resumed.state.crystals)
        resumed.deliverCatch()
        precondition((resumed.state.diamonds, resumed.state.crystals) == rewards)
        resumed.acknowledgeDiscovery(sad)
        precondition(resumed.state.pendingDiscoveries == [hatch, sad])
        resumed.acknowledgeDiscovery(hatch)
        resumed.acknowledgeDiscovery(sad)
        resumed.tick(at: start.addingTimeInterval(120))
        precondition(resumed.catchMold(cave) && resumed.state.pendingDiscoveries?.isEmpty == true)
        let reopened = RanchGame(defaults: db, now: resumed.now, saveKey: game.saveKey)
        precondition(reopened.state.pendingDiscoveries?.isEmpty == true)

        var legacy = RanchSave()
        legacy.discovered = Set(MoldKind.allCases.filter { $0.isCore && $0 != .cave })
        legacy.expedition = ExpeditionSave(net: [.cave, .cave])
        let migrated = RanchGame(defaults: db, now: start, saveKey: "legacy-net", initialState: legacy)
        precondition(migrated.coreDiscovered == MoldKind.coreCount && migrated.starfallReady)
        precondition(migrated.nextDiscovery == nil && migrated.netCount == 2)
        let restored = RanchGame(defaults: db, now: start, saveKey: migrated.saveKey)
        precondition(restored.landStarMold()?.home == .cave)
        precondition(restored.deliverCatch().count == 2 && restored.state.molds.filter { $0.kind == .star }.count == 1)
        precondition(restored.state.diamonds == legacy.diamonds + 1 && restored.state.crystals == legacy.crystals + 1)
    }

    @MainActor static func checkStarfall(_ db: UserDefaults) {
        let now = Date()
        var seed = RanchSave()
        seed.discovered = Set(MoldKind.allCases.filter { $0.isCore && $0 != .eventide })
        seed.habitat = .tuft
        seed.expedition = ExpeditionSave(routes: Set(Habitat.flightChart.prefix(5)))
        seed.eggs = [Incubation(kind: .eventide, hatchAt: now, island: .rift)]
        let game = RanchGame(defaults: db, now: now, saveKey: "starfall", initialState: seed)
        let final = MoldDiscovery(kind: .eventide, source: .hatched)
        precondition(game.coreDiscovered == 83 && game.nextDiscovery == final)
        precondition(!game.starfallReady && game.landStarMold() == nil && !game.state.discovered.contains(.star))

        let waiting = RanchGame(defaults: db, now: now, saveKey: game.saveKey)
        precondition(waiting.nextDiscovery == final)
        waiting.acknowledgeDiscovery(final)
        let landing = RanchGame(defaults: db, now: now, saveKey: game.saveKey)
        precondition(landing.starfallReady && landing.nextDiscovery == nil && landing.coreDiscovered == 83)
        precondition(landing.landStarMold()?.home == .tuft)
        let arrived = MoldDiscovery(kind: .star, source: .arrived)
        precondition(landing.nextDiscovery == arrived && landing.landStarMold() == nil)
        precondition(landing.state.diamonds == seed.diamonds + 1 && landing.state.crystals == seed.crystals + 1)

        let reopened = RanchGame(defaults: db, now: now, saveKey: game.saveKey)
        precondition(reopened.nextDiscovery == arrived && reopened.state.molds.filter { $0.kind == .star }.count == 1)
        reopened.acknowledgeDiscovery(arrived)
        precondition(reopened.nextDiscovery == nil && !reopened.starfallReady && reopened.landStarMold() == nil)

        seed.discovered.insert(.star)
        let alreadyReceived = RanchGame(defaults: db, now: now, saveKey: "old-star", initialState: seed)
        alreadyReceived.acknowledgeDiscovery(final)
        precondition(!alreadyReceived.starfallReady && alreadyReceived.landStarMold() == nil)
    }

    @MainActor static func checkChapterAnnouncements(_ db: UserDefaults) {
        let start = Date()
        let slot = "chapterAnnouncements"
        var seed = RanchSave()
        seed.wormsCleared = 2
        seed.lastUpdate = start
        var expedition = ExpeditionSave()
        expedition.net = [.cave, .cave]
        seed.expedition = expedition
        let game = RanchGame(defaults: db, now: start, saveKey: slot, initialState: seed)
        precondition(game.unannouncedChapter == nil)
        game.deliverCatch()
        precondition(game.unannouncedChapter == 0)
        game.markChapterAnnounced(1)
        precondition(game.unannouncedChapter == 0)
        game.markChapterAnnounced(0)
        let reopened = RanchGame(defaults: db, now: start, saveKey: slot)
        precondition(reopened.canClaim && reopened.unannouncedChapter == nil)
        reopened.claimChapter()
        precondition(reopened.unannouncedChapter == 1)
        reopened.markChapterAnnounced(1)
        reopened.claimChapter()
        precondition(reopened.unannouncedChapter == nil)
    }

    @MainActor static func checkPastureDisplay(_ db: UserDefaults) {
        var seed = RanchSave()
        seed.molds = (0..<200).map { RanchMold(kind: $0.isMultiple(of:2) ? .slime : .cave) }
        seed.molds[199] = RanchMold(kind:.prismoth)
        let remote = RanchMold(kind:.angel,island:.forest)
        seed.molds.append(remote)
        seed.expedition = ExpeditionSave()
        seed.expedition?.net = Array(repeating:.slime,count:96)
        let game = RanchGame(defaults:db,saveKey:"pastureDisplay",initialState:seed)
        let delivery = game.deliverCatch()
        let arrivals = Set(delivery.map(\.id))
        let active = Set(seed.molds.prefix(2).map(\.id))
        func select(_ arrivals: Set<UUID>, departing: Int = 0) -> [RanchMold] {
            PastureDisplay.residents(from:game.residents,level:3,arrivals:arrivals,
                                     interacting:active,departing:departing)
        }
        let crowded = select(arrivals)
        let shown = Set(crowded.map(\.id))
        precondition(crowded.count == 60 && shown.count == 60 && active.isSubset(of:shown))
        precondition(!shown.contains(remote.id) && !shown.isDisjoint(with:arrivals))
        precondition(Set(crowded.map(\.kind)) == [.slime,.cave,.prismoth] && select(arrivals) == crowded)
        precondition(select(arrivals,departing:1).count == 59 && select([]).count == 36)
        precondition(game.population == 297 && game.residents.count == 296 && game.netCount == 0)
        let reloaded = RanchGame(defaults:db,saveKey:"pastureDisplay")
        precondition(reloaded.state.molds == game.state.molds && reloaded.income == game.income)

        let species = MoldKind.allCases.map { RanchMold(kind:$0) }
        let hatch = species[0]
        let variety = PastureDisplay.residents(from:species,level:0,arrivals:[hatch.id],interacting:[],departing:0)
        precondition(variety.contains(hatch) && Set(variety.map(\.kind)).count == 60)
        let small = Array(species.prefix(8))
        precondition(PastureDisplay.residents(from:small,level:0,arrivals:[],interacting:[],departing:0) == small)
    }

    @MainActor static func checkWormHunt(_ db: UserDefaults) {
        let keeper: TrailPoint = [0,0]
        let tooClose: TrailPoint = [1,0]
        let nearby: TrailPoint = [8,0]
        let farther: TrailPoint = [0,-11]
        let spawn = TrailNavigation.wormBurrow(near:[tooClose,nearby,farther],awayFrom:keeper,
                                               canReach:{ _,_ in true },onScreen:{ _ in false })!
        precondition(spawn.prey == nearby && simd_distance(spawn.point,nearby) < 3.5)
        precondition(simd_distance(PlanetSurface.point(spawn.point,0),PlanetSurface.point(keeper,0)) >= 6.5)
        let visible = TrailNavigation.wormBurrow(near:[nearby,farther],awayFrom:keeper,
                                                 canReach:{ _,_ in true },onScreen:{ $0.y < -8 })
        precondition(visible?.prey == farther)
        precondition(TrailNavigation.wormBurrow(near:[tooClose],awayFrom:keeper,canReach:{ _,_ in true },onScreen:{ _ in true }) == nil)
        precondition(TrailNavigation.wormBurrow(near:[nearby],awayFrom:keeper,canReach:{ _,_ in false },onScreen:{ _ in true }) == nil)

        let now = Date()
        var seed = RanchSave()
        seed.molds.append(RanchMold(kind:.cave))
        let game = RanchGame(defaults:db,now:now,saveKey:"worm-hunt",initialState:seed)
        game.tick(at:now.addingTimeInterval(25))
        game.delayWorm(game.activeWorms[0].id)
        game.tick(at:now.addingTimeInterval(29))
        precondition(game.activeWorms.isEmpty)
        game.tick(at:now.addingTimeInterval(30))
        let worm = game.activeWorms[0]
        game.tick(at:now.addingTimeInterval(35))
        precondition(game.wormPreyKinds == [.slime] && !game.feedWorm(worm.id,resident:seed.molds[2].id))
        precondition(game.feedWorm(worm.id,resident:seed.molds[0].id) && game.wormPreyKinds.isEmpty)
        game.tick(at:now.addingTimeInterval(41))
        let wild = Habitat.cave.trail.wildlife[0]
        precondition(game.feedWorm(worm.id,nest:wild) && !game.isAvailable(wild) && game.activeWorms.isEmpty)
        precondition(game.health == RanchGame.maxKeeperHealth)
        precondition(game.state.notices?.map(\.event) == [.lost(.slime,.cave)])
    }

    @MainActor static func checkLateWavesAndWildDiamonds(_ db: UserDefaults) {
        let start = Date()
        var seed = RanchSave()
        seed.rabbit = RabbitProgress(finished: true)
        seed.wormsCleared = 11
        seed.faeries = 1
        seed.upgrades[.deathRay] = 1
        seed.expedition = ExpeditionSave(routes: Set(Habitat.flightChart))
        var previousWaveHealth = 0
        var previousSpeed: Float = 0
        for planet in Habitat.flightChart {
            seed.habitat = planet
            let map = planet.trail
            seed.expedition?.gates = Set(map.areas.map { map.gateID($0.id) })
            let game = RanchGame(defaults: db, now: start, saveKey: "wild-rewards", initialState: seed)
            game.tick(at: start.addingTimeInterval(12))
            let wave = game.activeWorms
            let lead = wave[0]
            let health = wave.reduce(0) { $0 + $1.maxHealth }
            precondition(wave.count <= 6 && health >= previousWaveHealth && lead.pursuitSpeed > previousSpeed)
            previousWaveHealth = health
            previousSpeed = lead.pursuitSpeed
            if planet == .rift {
                precondition(wave.count == 6 && lead.size == .colossal && lead.health == 30)
                let food = map.wildlife
                precondition(food.count >= lead.size.appetite)
                for meal in 1...lead.size.appetite {
                    let hungry = game.activeWorms.first { $0.id == lead.id }!
                    game.tick(at: hungry.nextBite.addingTimeInterval(0.01))
                    precondition(game.feedWorm(lead.id, nest: food[meal - 1]))
                    let remaining = game.activeWorms.first { $0.id == lead.id }
                    precondition(meal == 11 ? remaining == nil : remaining?.meals == meal)
                }
                let beforeRay = game.state.spores
                game.fireDeathRay()
                precondition(game.state.spores == beforeRay + 490)
                precondition(game.state.wormsCleared == 16 && game.state.diamonds == 2)
                game.fireDeathRay()
                precondition(game.state.diamonds == 2 && game.state.spores == beforeRay + 490)
                game.tick(at: start.addingTimeInterval(90))
                precondition(game.captureFaerie(roll: { 0 }) != nil && game.state.faeries == 2 && game.state.diamonds == 2)
                let resumed = RanchGame(defaults: db, now: game.now, saveKey: game.saveKey)
                precondition(resumed.openFaeriePod(resumed.state.pendingFaeriePod!.id))
                resumed.tick(at: game.now.addingTimeInterval(91))
                precondition(resumed.captureFaerie() != nil && resumed.state.faeries == 3 && resumed.state.diamonds == 3)
                precondition(resumed.captureFaerie() == nil && resumed.state.diamonds == 3)
            }
        }
        precondition([WormSize.grub, .juvenile, .giant, .colossal].map(\.appetite) == [2, 4, 7, 11])

        seed.habitat = .cave
        seed.wormsCleared = 2
        let third = RanchGame(defaults: db, now: start, saveKey: "fourth-worm", initialState: seed)
        third.tick(at: start.addingTimeInterval(12))
        let first = third.activeWorms[0]
        third.tick(at: first.nextBite)
        precondition(third.feedWorm(first.id, nest: Habitat.cave.trail.wildlife[0]))
        let beforeHit = third.state.spores
        precondition(!third.hitWorm(first.id, damage: 1) && third.state.spores == beforeHit)
        precondition(third.hitWorm(first.id, damage: first.health) && third.state.diamonds == 0)
        precondition(third.state.spores == beforeHit + 35)
        let fourth = RanchGame(defaults: db, now: third.now, saveKey: third.saveKey)
        fourth.tick(at: third.now.addingTimeInterval(12))
        let next = fourth.activeWorms[0]
        precondition(fourth.hitWorm(next.id, damage: next.health) && fourth.state.diamonds == 1)
        precondition(fourth.state.wormsCleared == 4 && !fourth.hitWorm(next.id))
    }

    @MainActor static func checkFaeriePods(_ db: UserDefaults) {
        let midnight = Calendar.current.startOfDay(for: Date())
        let start = midnight.addingTimeInterval(-200)
        var seed = RanchSave()
        seed.faeries = 2
        seed.level = 12
        seed.lastUpdate = start
        let game = RanchGame(defaults: db, now: start, saveKey: "faerie-pods", initialState: seed)
        game.tick(at: start.addingTimeInterval(90))
        let purse = game.state.spores
        let base = game.captureFaerie(roll: { 99 })!
        let pod = game.state.pendingFaeriePod!
        precondition(pod.catchSpores == base && pod.catchDiamond && pod.reward == .diamonds(25))
        precondition(game.state.spores == purse + base && game.state.diamonds == 1)
        let resumed = RanchGame(defaults: db, now: game.now, saveKey: game.saveKey)
        precondition(resumed.state.pendingFaeriePod == pod && !resumed.openFaeriePod(UUID()))
        precondition(resumed.openFaeriePod(pod.id) && !resumed.openFaeriePod(pod.id))
        precondition(resumed.state.diamonds == 26)
        resumed.tick(at: start.addingTimeInterval(180))
        precondition(resumed.captureFaerie(roll: { 3 }) != nil && resumed.state.pendingFaeriePod == nil)
        resumed.tick(at: midnight.addingTimeInterval(100))
        precondition(resumed.captureFaerie(roll: { 90 }) != nil)
        let tomorrow = resumed.state.pendingFaeriePod!
        precondition(tomorrow.reward == .diamonds(5) && resumed.openFaeriePod(tomorrow.id))
        resumed.tick(at: midnight.addingTimeInterval(215))
        var rolls = [2,70].makeIterator()
        let laterBase = resumed.captureFaerie(roll: { rolls.next()! })!
        let bonus = resumed.state.pendingFaeriePod!
        let beforeOpen = resumed.state.spores
        precondition(bonus.reward == .spores(laterBase*2) && resumed.openFaeriePod(bonus.id))
        let saved = RanchGame(defaults: db, now: resumed.now, saveKey: resumed.saveKey)
        precondition(saved.state.pendingFaeriePod == nil && saved.state.spores == beforeOpen+laterBase*2)

        let distribution = (0..<100).map { FaeriePod(catchSpores: 101, catchDiamond: false, percentile: $0).reward }
        for (prize,frequency): (FaeriePod.Reward,Int) in [(.spores(76),70),(.spores(202),20),(.diamonds(5),8),(.diamonds(25),2)] {
            precondition(distribution.filter { $0 == prize }.count == frequency)
        }
    }

    @MainActor static func checkPlanetProgression(_ db: UserDefaults) {
        let order: [Habitat] = [.cave,.forest,.saltern,.yurt,.tuft,.apartment,.yacht,.space,.dream,.rift]
        precondition(Habitat.flightChart == order && Set(order) == Set(Habitat.allCases))
        for (origin, destination) in zip(order,order.dropFirst()) {
            precondition(FlightGoal.route(to:destination)?.origin == origin)
        }
        let oldRoutes = Set(order).subtracting([.saltern,.tuft])
        var seed = RanchSave()
        seed.habitat = .rift
        seed.expedition = ExpeditionSave(routes:oldRoutes)
        seed.spores = 100_000
        seed.homesteads = [.forest:Homestead(delivered:12,broods:6)]
        let game = RanchGame(defaults:db,now:seed.lastUpdate,saveKey:"new-route",initialState:seed)
        precondition(game.state.habitat == .forest && game.nextPlanet == .saltern)
        game.travel(to:.yurt)
        precondition(game.state.habitat == .forest && game.state.spores == seed.spores)
        game.travel(to:.saltern)
        precondition(game.state.habitat == .saltern && game.nextPlanet == .yurt && !game.routeReady(.yurt))
        for habitat in order {
            let local = Set(habitat.trail.wildlife.map(\.kind))
            precondition(Set(habitat.endemicSpecies).isSubset(of:local))
            for other in order where other != habitat {
                precondition(local.isDisjoint(with:other.endemicSpecies))
            }
            if habitat == .saltern || habitat == .tuft {
                precondition(local == Set(habitat.endemicSpecies))
                for kind in local {
                    precondition(kind.wildHome?.habitat == habitat && !game.canBreed(kind))
                }
            }
        }
        let nest = Habitat.saltern.trail.wildlife[0]
        precondition(game.catchMold(nest) && game.deliverCatch().first?.kind == nest.kind && game.canBreed(nest.kind))
        let loaded = RanchGame(defaults:db,saveKey:"new-route")
        precondition(loaded.state.habitat == .saltern && loaded.nextPlanet == .yurt && loaded.state.discovered.contains(nest.kind))
    }

    @MainActor static func checkNurseryOrder(_ db: UserDefaults) {
        var seed = RanchSave()
        seed.discovered = Set(MoldKind.allCases)
        seed.molds = [.slime,.cave].map { RanchMold(kind:$0) }
        seed.molds += [.brineSkater,.saltcube,.rock,.tassel,.cloud,.flower,.velvetGill].map { RanchMold(kind:$0,island:.forest) }
        let game = RanchGame(defaults:db,saveKey:"nursery-order",initialState:seed)
        let order = game.nurseryRecipes(highlighting:[.bacteria]).map(\.kind)
        precondition(order.first == .bacteria)
        let expected: [MoldKind] = [.saltcube,.scarletFan,.tassel,.pompom,.lullaby]
        precondition(order.filter(expected.contains) == expected)
        precondition(order.firstIndex(of:.pompom)! < order.firstIndex(of:.eventide)!)
    }

    @MainActor static func checkRanchFeedback(_ db: UserDefaults) {
        let now = Date()
        var seed = RanchSave()
        seed.lastUpdate = now.addingTimeInterval(-300)
        seed.spores = 2000
        seed.keeperHealth = 2
        seed.keeper = KeeperAppearance()
        seed.rabbit = RabbitProgress(finished:true)
        seed.affection = [.slime:11]
        seed.homesteads = [.cave:Homestead(buildings:[.plot:1,.lodge:1,.trough:1],harvestAt:now)]
        for home in [Habitat.cave,.forest,.forest] {
            seed.eggs.append(Incubation(kind:.slime,hatchAt:now.addingTimeInterval(-15),island:home))
        }
        seed.eggs.append(Incubation(kind:.cave,hatchAt:now))
        let game = RanchGame(defaults:db,now:now,saveKey:"ranchFeedback",initialState:seed)
        precondition(game.state.notices?.map(\.event) == [.hatched(1,.cave),.hatched(2,.forest)])
        precondition(game.state.pendingDiscoveries?.map(\.kind) == [.cave])
        precondition(game.cloverReady && game.herdHungry && game.unseenPairings.isEmpty)
        game.feedHerd()
        precondition(!game.herdHungry && game.takeBondCelebrations() == [.slime:1])
        precondition(game.takeBondCelebrations().isEmpty && game.canIncubate(.bacteria))
        precondition(game.unseenPairings.contains(.bacteria))
        game.acknowledgePairings(game.unseenPairings)
        precondition(game.unseenPairings.isEmpty)
        game.tendGarden()
        precondition(!game.cloverReady && game.restAtHome() && !game.restAtHome())
        precondition(game.farm.cloverGrowth(at:game.now) == nil)
        game.tendGarden()
        precondition(game.farm.cloverGrowth(at:game.now) == 0)
        precondition(game.farm.cloverGrowth(at:game.now.addingTimeInterval(Homestead.cloverGrowingTime/2)) == 0.5)
        precondition(game.farm.cloverGrowth(at:game.farm.harvestAt!) == 1)
        let marker = Habitat.cave.trail.markers[0], before = game.state.spores
        precondition(game.read(marker) && !game.read(marker) && game.state.spores == before+Double(RanchGame.trailMarkerReward))
        let notices = game.state.notices!
        game.acknowledgeNotice(notices[1].id)
        precondition(game.state.notices == notices)
        game.acknowledgeNotice(notices[0].id)
        let reopened = RanchGame(defaults:db,now:game.now,saveKey:game.saveKey)
        precondition(reopened.state.notices == [notices[1]] && reopened.unseenPairings.isEmpty)
        reopened.acknowledgeNotice(notices[1].id)
        precondition(reopened.state.notices?.isEmpty == true)
    }

    @MainActor static func checkFlightFeedback(_ db: UserDefaults) {
        let start = Date()
        var seed = RanchSave()
        seed.lastUpdate = start
        seed.homesteads = [.cave:Homestead(delivered:5,broods:2), .forest:Homestead(delivered:6,broods:3)]
        seed.spores = 509
        let game = RanchGame(defaults:db,now:start,saveKey:"flightFeedback",initialState:seed)
        precondition(game.readyDestination == nil && !game.markFlightAnnounced(.forest))
        let resident = seed.molds[0]
        _ = game.tapResident(resident.id)
        precondition(game.readyDestination == .forest && !game.markFlightAnnounced(.saltern))
        precondition(game.markFlightAnnounced(.forest))
        game.raiseLevel()
        precondition(game.readyDestination == nil)
        let reopened = RanchGame(defaults:db,now:start,saveKey:game.saveKey)
        let timeToFare = ceil((510 - reopened.state.spores) / reopened.income)
        reopened.tick(at:start.addingTimeInterval(timeToFare + 1))
        precondition(reopened.readyDestination == .forest && !reopened.markFlightAnnounced(.forest))
        reopened.travel(to:.forest)
        precondition(reopened.readyDestination == nil)
        var later = reopened.state
        later.spores = 2000
        let next = RanchGame(defaults:db,now:reopened.now,saveKey:"nextFlight",initialState:later)
        precondition(next.readyDestination == .saltern && next.markFlightAnnounced(.saltern))
        later.expedition?.routes = Set(Habitat.flightChart)
        let complete = RanchGame(defaults:db,now:start,saveKey:"allFlights",initialState:later)
        precondition(complete.readyDestination == nil)
    }

    @MainActor static func checkWavesAndConstruction(_ db: UserDefaults) {
        let start = Date()
        var save = RanchSave()
        save.lastUpdate = start
        save.keeper = KeeperAppearance()
        save.spores = 40_000
        let game = RanchGame(defaults: db, now: start, saveKey: "wave-tutorial", initialState: save)
        game.tick(at: start.addingTimeInterval(60))
        precondition(game.activeWorms.isEmpty && game.wormWarningSeconds == nil)
        game.finishRabbitWalkthrough()
        game.tick(at: start.addingTimeInterval(65.9))
        precondition(game.wormWarningSeconds == nil)
        game.tick(at: start.addingTimeInterval(66))
        precondition(game.wormWarningSeconds == 3)
        game.tick(at: start.addingTimeInterval(96), encountersActive: false)
        precondition(game.wormWarningSeconds == 3)
        for seconds in 1...2 {
            game.tick(at: start.addingTimeInterval(Double(96+seconds)))
            precondition(game.wormWarningSeconds == 3-seconds)
        }
        game.tick(at: start.addingTimeInterval(99))
        precondition(game.activeWorms.map(\.size) == [.grub] && game.wormWarningSeconds == nil)

        save.rabbit = RabbitProgress(finished: true)
        save.wormsCleared = 2
        for (level, expected) in [(1, [WormSize.grub, .grub]), (8, [.giant, .juvenile, .grub]),
                                  (13, [.colossal, .colossal, .giant, .giant, .juvenile])] {
            save.level = level
            let yard = RanchGame(defaults: db, now: start, saveKey: "waves", initialState: save)
            yard.tick(at: start.addingTimeInterval(12))
            precondition(yard.activeWorms.map(\.size) == expected)
            let attackers = yard.activeWorms
            yard.tick(at: start.addingTimeInterval(112), encountersActive: false)
            precondition(yard.activeWorms.map(\.id) == attackers.map(\.id))
            for worm in attackers {
                let expectedSpores = [30, 60, 100, 170][worm.size.rawValue]
                let balance = yard.state.spores
                precondition(yard.hitWorm(worm.id, damage: worm.health))
                precondition(yard.state.diamonds == yard.state.wormsCleared / 4)
                precondition(!yard.hitWorm(worm.id) && yard.state.spores == balance + Double(expectedSpores))
            }
            precondition(yard.activeWorms.isEmpty)
            yard.tick(at: start.addingTimeInterval(124))
            precondition(yard.activeWorms.isEmpty)
            yard.tick(at: start.addingTimeInterval(135))
            precondition(yard.activeWorms.count == expected.count)
        }
        save.level = 1
        save.upgrades = [.laser: 3, .deathRay: 1]
        let yard = RanchGame(defaults: db, now: start, saveKey: "expanded-ranch", initialState: save)
        yard.tick(at: start.addingTimeInterval(12))
        precondition(yard.activeWorms.count == 4)
        yard.fireDeathRay()
        precondition(yard.activeWorms.isEmpty && yard.state.wormsCleared == 6 && yard.state.diamonds == 1)

        for building in RanchBuilding.allCases {
            for _ in 0..<3 { yard.build(building) }
            let balance = yard.state.spores
            yard.build(building)
            precondition(yard.farm.level(building) == 3 && yard.state.spores == balance)
        }
        for tier in 4...5 {
            yard.expandPasture()
            for building in RanchBuilding.allCases {
                yard.build(building)
                precondition(yard.farm.level(building) == tier)
            }
        }
        yard.expandPasture()
        yard.expandPasture()
        let formerMax = RanchGame(defaults: db, now: yard.now, saveKey: yard.saveKey)
        precondition(formerMax.pastureLevel == 4 && formerMax.pastureCapacity == 30 && formerMax.pasturePrice == 3_600)
        let beforeFinal = yard.state.spores
        precondition(yard.expandPasture() && yard.state.spores == beforeFinal - 3_600)
        precondition(yard.pastureCapacity == nil && yard.farm.cropYield == 25)
        let balance = yard.state.spores
        yard.expandPasture()
        for building in RanchBuilding.allCases { yard.build(building) }
        let reloaded = RanchGame(defaults: db, now: yard.now, saveKey: yard.saveKey)
        precondition(reloaded.state.spores == balance && reloaded.pastureLevel == 5)
        precondition(reloaded.farm.buildings == yard.farm.buildings && reloaded.pasturePrice == nil)
        let mill = RanchBuilding.trough.lot(at: 5)
        var legacy = reloaded.state
        let sentry = TrailPylon(id: UUID(), x: mill.center.x, z: mill.center.y, level: 1)
        legacy.upgrades[.sentry] = 1
        legacy.expedition?.pylons[yard.site.key] = [sentry]
        let migrated = RanchGame(defaults: db, now: yard.now, saveKey: "rebuilt-mill", initialState: legacy)
        precondition(migrated.pylons(at: migrated.site).isEmpty && migrated.expedition.packedSentries == [sentry.id])
        precondition(migrated.placementIssue(at: mill.center, in: Habitat.cave.trail, packed: sentry.id) != nil)
        precondition(RanchGame(defaults: db, now: yard.now, saveKey: migrated.saveKey).expedition.packedSentries == [sentry.id])
        for level in 1...RanchBuilding.maxLevel {
            let lots = RanchBuilding.allCases.map { $0.lot(at: level) } + [TrailMap.nurseryLot]
            let land = RanchBuilding.requiredPasture(for: level)
            for lot in lots {
                precondition(Habitat.cave.trail.inPasture(lot.center + lot.size/2, level: land))
                precondition(Habitat.cave.trail.inPasture(lot.center - lot.size/2, level: land))
                precondition(!lots.contains { $0.overlaps(lot.entrance, clearance: 0.35) })
            }
        }
        for planet in Habitat.allCases {
            let map = planet.trail, size = TrailMap.pastureSize(RanchGame.maxPastureLevel)
            for side: Float in [-1, 1] {
                let gate = TrailMap.ranchCenter + [0, side*size.y]
                precondition(map.height(at: gate, gates: []) != nil)
                for i in 0...24 {
                    let offset = size * (Float(i)/12 - 1)
                    precondition(map.height(at: TrailMap.ranchCenter + [offset.x, side*size.y], gates: []) != nil)
                    precondition(map.height(at: TrailMap.ranchCenter + [side*size.x, offset.y], gates: []) != nil)
                }
            }
        }
    }

    @MainActor static func checkScuffles(_ db: UserDefaults) {
        let start = Date()
        var seed = RanchSave()
        seed.molds = [RanchMold(kind: .slime), RanchMold(kind: .slime), RanchMold(kind: .cave), RanchMold(kind: .cave)]
        let game = RanchGame(defaults: db, now: start, saveKey: "scuffle", initialState: seed)
        game.tick(at: start.addingTimeInterval(91))
        let pair = Array(game.residents.prefix(2))
        if case .fight = game.scuffle(pair[0], pair[1], roll: 0.08) {} else { preconditionFailure("Expected a scuffle") }
        if let _ = game.scuffle(pair[0], pair[1], roll: 0) { preconditionFailure("Scuffle cooldown failed") }
        game.tick(at: start.addingTimeInterval(212))
        if case .exploded(let id) = game.scuffle(pair[0], pair[1], roll: 0) {
            precondition(!game.state.molds.contains { $0.id == id })
            precondition(game.state.molds.contains { $0.kind == .slime })
        } else { preconditionFailure("Expected an explosion") }
        let restored = RanchGame(defaults: db, now: start.addingTimeInterval(212), saveKey: "scuffle")
        precondition(restored.state.molds.count == 3)
        precondition(WormSize.grub.biteDelay < 8.5 && WormSize.colossal.biteDelay < 6)
    }

    @MainActor static func checkHerdCare(_ db: UserDefaults) throws {
        let now = Date()
        var seed = RanchSave()
        seed.spores = 900
        seed.molds = (0..<8).map { _ in RanchMold(kind:.slime) }
        let crowded = RanchGame(defaults:db,now:now,saveKey:"crowded-care",initialState:seed)
        let roomy = RanchGame(defaults:db,now:now,saveKey:"roomy-care",initialState:seed)
        roomy.expandPasture()
        precondition(crowded.needsPastureTip && !roomy.needsPastureTip)
        crowded.showPastureTip()
        let revisited = RanchGame(defaults:db,now:now,saveKey:crowded.saveKey)
        precondition(!revisited.needsPastureTip && revisited.farm.lastPastureTipLevel == 0)
        precondition(crowded.strayCheckInterval < roomy.strayCheckInterval && crowded.scuffleChance > roomy.scuffleChance)
        precondition(roomy.checkFence(roll:0.30) == nil)
        let runaway = crowded.checkFence(roll:0.30)!
        let nest = crowded.strayNest!
        precondition(!Habitat.cave.trail.inPasture(nest.position,level:crowded.pastureLevel))
        precondition(crowded.checkFence(roll:0) == nil && crowded.catchMold(nest))
        precondition(crowded.deliverCatch().first?.id == runaway.id && crowded.checkFence(roll:0.30) != nil)

        seed.spores = 100_000
        seed.molds = (0..<120).map { _ in RanchMold(kind:.slime) }
        let collector = RanchGame(defaults:db,now:now,saveKey:"collector",initialState:seed)
        for level in 0..<RanchGame.maxPastureLevel {
            precondition(collector.pastureLevel == level && collector.needsPastureTip)
            collector.showPastureTip()
            precondition(!collector.needsPastureTip && collector.expandPasture())
        }
        let open = RanchGame(defaults:db,now:now,saveKey:collector.saveKey)
        precondition(open.pastureCapacity == nil && !open.needsPastureTip && open.pasturePrice == nil)
        precondition(open.residents.count == 120 && open.checkFence(roll:0.30) == nil)
        seed.expedition = open.expedition
        seed.molds = Array(seed.molds.prefix(5))
        let small = RanchGame(defaults:db,now:now,saveKey:"small-open",initialState:seed)
        precondition(open.strayCheckInterval == small.strayCheckInterval && open.scuffleChance == small.scuffleChance)

        roomy.build(.plot)
        roomy.build(.trough)
        roomy.build(.lodge)
        let hungryRisk = roomy.scuffleChance
        roomy.feedHerd()
        let fedRisk = roomy.scuffleChance
        roomy.build(.plot)
        roomy.build(.trough)
        roomy.build(.lodge)
        precondition(roomy.scuffleChance < fedRisk && fedRisk < hungryRisk)

        let first = roomy.residents[0], second = roomy.residents[1]
        let baby = roomy.bump(first,second,roll:0)
        precondition(baby != nil && roomy.bump(first,first,roll:0) == nil)
        let egg = roomy.localEggs[0]
        let reloaded = RanchGame(defaults:db,now:now,saveKey:roomy.saveKey)
        reloaded.tick(at:egg.hatchAt)
        let hatches = reloaded.takeHatches()
        precondition(hatches.count == 1 && hatches.values.first == [first.id,second.id])
        precondition(reloaded.residents.contains { hatches[$0.id] != nil && $0.kind == baby })
        precondition(reloaded.takeHatches().isEmpty)

        let oldEgg = try JSONDecoder().decode(Incubation.self,from:Data(#"{"kind":1,"hatchAt":100}"#.utf8))
        precondition(oldEgg.parents == nil)
    }

    @MainActor static func checkFirstWormLesson(_ db: UserDefaults, now: Date) {
        var seed = RanchSave()
        seed.keeper = KeeperAppearance()
        seed.rabbit = RabbitProgress(finished:true)
        let key = "worm-lesson"
        let game = RanchGame(defaults:db,now:now,saveKey:key,initialState:seed)
        game.tick(at:now.addingTimeInterval(25))
        precondition(game.rabbitTip == .worm && !game.rabbit.tips.contains(.worm))
        game.showRabbitTip(.worm)
        precondition(game.rabbitTip == .worm && game.rabbit.tips.contains(.worm))
        let reloaded = RanchGame(defaults:db,now:now,saveKey:key)
        reloaded.tick(at:now.addingTimeInterval(25))
        precondition(!reloaded.activeWorms.isEmpty && reloaded.rabbitTip != .worm)
        let first = game.activeWorms[0]
        for _ in 0..<first.health { _ = game.hitWorm(first.id) }
        game.tick(at:now.addingTimeInterval(65))
        precondition(!game.activeWorms.isEmpty && game.rabbitTip != .worm)
        for kind in [RabbitTip.trailGate,.hideaway] {
            game.showRabbitTip(kind)
            precondition(game.canShowRabbitTip(kind))
            game.dismissRabbitTip(kind)
            precondition(!game.canShowRabbitTip(kind))
        }
        seed.wormsCleared = 1
        let veteran = RanchGame(defaults:db,now:now,saveKey:"prior-worm",initialState:seed)
        precondition(veteran.rabbit.tips.contains(.worm))
        seed.wormsCleared = 0
        let newSave = RanchGame(defaults:db,now:now,saveKey:"fresh-worm",initialState:seed)
        precondition(!newSave.rabbit.tips.contains(.worm))
    }

    @MainActor static func checkOfflineUpgrades(_ db: UserDefaults) throws {
        var save = RanchSave()
        save.diamonds = 4
        let key = "offline-upgrades"
        db.set(try JSONEncoder().encode(save), forKey: key)
        var date = save.lastUpdate
        var game = RanchGame(defaults: db, now: date, saveKey: key)
        precondition(game.offlineHarvest == .standard && game.offlineHarvest.rate == 0.01)
        precondition(!game.buyOfflineUpgrade(to: .double) && game.state.diamonds == 4)
        precondition(game.creditPurchase(100, reward: .diamonds(31)))
        precondition(!game.buyOfflineUpgrade(to: .tenfold))

        let normalIncome = game.income
        let levels: [(OfflineHarvest, Double, Int)] = [(.double, 0.02, 30), (.fivefold, 0.05, 20), (.tenfold, 0.10, 0)]
        for (tier, rate, remainingDiamonds) in levels {
            precondition(game.buyOfflineUpgrade(to: tier))
            precondition(!game.buyOfflineUpgrade(to: tier))
            let balance = game.state.spores
            game.endSession()
            date = date.addingTimeInterval(86_400)
            game = RanchGame(defaults: db, now: date, saveKey: key)
            precondition(game.offlineHarvest == tier && game.offlineHarvest.rate == rate)
            precondition(game.state.diamonds == remainingDiamonds && game.income == normalIncome)
            let payout = normalIncome * 10_800 * rate
            precondition(abs(game.state.spores - balance - payout) < 0.001)
            let paidBalance = game.state.spores
            game.resume(at: date)
            precondition(game.state.spores == paidBalance)
        }
        precondition(game.offlineHarvest.nextUpgrade == nil)
        let other = RanchGame(defaults: db, now: date, saveKey: "other-offline-ranch", initialState: save)
        precondition(other.offlineHarvest == .standard && other.state.diamonds == 4)
    }

    @MainActor static func checkSporeEconomy(_ db: UserDefaults) {
        let start = Date()
        var save = RanchSave()
        save.lastUpdate = start
        let game = RanchGame(defaults: db, now: start, saveKey: "offline", initialState: save)
        game.resume(at: start.addingTimeInterval(120))
        let shortBalance = save.spores + game.income * 120 * 0.01
        precondition(abs(game.state.spores - shortBalance) < 0.001)
        let tomorrow = start.addingTimeInterval(86_400)
        game.resume(at: tomorrow)
        let longBalance = shortBalance + game.income * 10_800 * 0.01
        precondition(abs(game.state.spores - longBalance) < 0.001)
        game.resume(at: tomorrow)
        precondition(game.state.spores == longBalance)
        game.tick(at: tomorrow.addingTimeInterval(60))
        precondition(abs(game.state.spores - longBalance - game.income * 60) < 0.001)

        save.molds = (0..<50).map { _ in RanchMold(kind: .slime) }
        let loaded = RanchGame(defaults: db, now: tomorrow, saveKey: "offlineCap", initialState: save)
        precondition(abs(loaded.state.spores - save.spores - loaded.income * 108) < 0.001)
        precondition(loaded.state.spores - save.spores > 150)

        for hours in [1, 2, 3, 4] {
            let away = RanchGame(defaults: db, now: start, saveKey: "away-hours", initialState: save)
            let returned = start.addingTimeInterval(Double(hours) * 3_600)
            away.resume(at: returned)
            let expected = save.spores + away.income * Double(min(hours, 3)) * 36
            precondition(abs(away.state.spores - expected) < 0.001)
            let reopened = RanchGame(defaults: db, now: returned, saveKey: away.saveKey)
            precondition(reopened.state.spores == away.state.spores)
        }

        var herd = RanchSave()
        herd.lastUpdate = start
        herd.molds.append(RanchMold(kind: .slime, island: .forest))
        herd.homesteads = [.cave: Homestead(stray: herd.molds[1].id)]
        let species = MoldKind.allCases.filter { $0 != .metaphase && $0 != .god }.map { RanchMold(kind: $0) }
        herd.molds += species
        let taps = RanchGame(defaults: db, now: start, saveKey: "pats", initialState: herd)
        let first = herd.molds[0].id
        precondition(taps.tapResident(first) == 1 && taps.tapResident(first) == 1)
        precondition(taps.tapResident(herd.molds[1].id) == nil && taps.tapResident(herd.molds[2].id) == nil)
        precondition(taps.tapResident(UUID()) == nil && taps.state.spores == herd.spores + 2)
        var rewards: [MoldKind: Int] = [:]
        for mold in species {
            let before = taps.state.spores
            let reward = taps.tapResident(mold.id)!
            precondition(reward >= 1 && taps.state.spores == before + Double(reward))
            rewards[mold.kind] = reward
        }
        precondition(rewards[.slime] == 1 && rewards[.angry] == 2 && rewards[.brineSkater] == 6)
        precondition(rewards[.tassel] == 10 && rewards[.invisible] == 21 && rewards[.prismoth] == 23)
        precondition(rewards[.star] == 28)
        let balanceAfterTaps = taps.state.spores
        taps.endSession()
        precondition(taps.tapResident(first) == nil)
        let restored = RanchGame(defaults: db, now: start, saveKey: taps.saveKey)
        precondition(restored.state.spores == balanceAfterTaps)
        let last = species.last!
        precondition(restored.tapResident(last.id) == rewards[last.kind])

        let library = RanchLibrary(defaults: db)
        let owner = library.slots.first { $0.id == library.game.saveKey }!
        let token = library.game.purchaseToken()!
        let balance = library.game.state.spores
        let diamonds = library.game.state.diamonds
        library.newGame()
        let otherBalance = library.game.state.spores
        precondition(library.creditPurchase(1, reward: .spores(500), token: token))
        precondition(library.creditPurchase(2, reward: .diamonds(10), token: token))
        precondition(library.snapshot(of: owner)!.spores == balance + 500)
        precondition(library.snapshot(of: owner)!.diamonds == diamonds + 10)
        precondition(library.game.state.spores == otherBalance)
        precondition(library.game.state.diamonds == 0 && !library.game.exchangeDiamonds(for: .handful))
        let reopened = RanchLibrary(defaults: db)
        precondition(reopened.creditPurchase(1, reward: .spores(500), token: token))
        precondition(reopened.creditPurchase(2, reward: .diamonds(10), token: token))
        precondition(reopened.snapshot(of: owner)!.spores == balance + 500)
        precondition(reopened.snapshot(of: owner)!.diamonds == diamonds + 10)
        let other = reopened.slots.first { $0.id == reopened.game.saveKey }!
        precondition(reopened.open(owner))
        let beforeTrade = reopened.game.state.spores
        precondition(reopened.game.exchangeDiamonds(for: .pouch))
        precondition(reopened.game.state.spores == beforeTrade + 500 && reopened.game.state.diamonds == diamonds)
        precondition(reopened.open(other))
        reopened.delete(owner)
        precondition(reopened.creditPurchase(1, reward: .spores(500), token: token))
        precondition(reopened.creditPurchase(2, reward: .diamonds(10), token: token))
        precondition(reopened.game.state.diamonds == 0)
    }

    @MainActor static func checkProgressionPrices(_ db: UserDefaults) {
        var seed = RanchSave()
        seed.spores = 200_000
        seed.upgrades[.sentry] = 1
        seed.discovered.insert(.cave)
        seed.homesteads = [.cave: Homestead(buildings: [.plot: 1, .trough: 1, .lodge: 1])]
        let start = seed.lastUpdate
        var previous: [Double]?
        for (index, planet) in Habitat.flightChart.enumerated() {
            seed.expedition = ExpeditionSave(routes: Set(Habitat.flightChart.prefix(index + 1)))
            let game = RanchGame(defaults: db, now: start, saveKey: "prices", initialState: seed)
            let prices = [Double(game.pylonPrice), Double(game.pasturePrice!), Double(game.buildingPrice(.lodge)!),
                          game.upgradePrice(.laser), game.levelPrice, game.breedingPrice(.bacteria),
                          Double(game.adoptionPrice(.slime)), Double(planet.trail.areas[1].cost),
                          Double(planet.trail.areas[2].cost)]
            if let previous { precondition(zip(prices, previous).allSatisfy { $0.0 > $0.1 }) }
            previous = prices
            let purse = game.state.spores
            game.expandPasture(); game.build(.lodge); game.purchase(.laser); game.raiseLevel(); game.adopt(.slime)
            let spent = prices[1] + prices[2] + prices[3] + prices[4] + prices[6]
            precondition(game.state.spores == purse - spent)
            game.travel(to: planet)
            precondition(Double(game.pylonPrice) == prices[0] && game.breedingPrice(.bacteria) == prices[5])
            let quote = game.pylonPrice
            precondition(game.deployPylon(at: planet.trail.start, in: planet.trail))
            precondition(game.state.spores == purse - spent - Double(quote) && game.pylonPrice > quote)
            let next = game.pylonPrice
            game.travel(to: .cave)
            precondition(game.pylonPrice == next)
            let reloaded = RanchGame(defaults: db, now: start, saveKey: game.saveKey)
            precondition(reloaded.pylonPrice == next)
        }
        seed.expedition = ExpeditionSave(routes: [.cave, .forest, .saltern])
        seed.habitat = .saltern
        seed.spores = 79
        let short = RanchGame(defaults: db, now: start, saveKey: "short-sentry", initialState: seed)
        let map = Habitat.saltern.trail
        precondition(short.pylonPrice == 80 && short.buildingPrice(.plot) == 19)
        precondition(!short.deployPylon(at: map.start, in: map) && short.state.spores == 79)
        precondition(!short.expandPasture() && short.pastureLevel == 0)
    }

    @MainActor static func checkNurseryRush(_ db: UserDefaults) throws {
        let now = Date()
        var seed = RanchSave()
        seed.lastUpdate = now
        seed.diamonds = 8
        seed.discovered.insert(.bacteria)
        let parents = seed.molds.map(\.id)
        let near = Incubation(kind: .bacteria, hatchAt: now.addingTimeInterval(901), parents: parents)
        let far = Incubation(kind: .invisible, hatchAt: now.addingTimeInterval(14_400), island: .dream)
        let legacy = try JSONDecoder().decode(Incubation.self, from: Data(#"{"kind":7,"hatchAt":900000000}"#.utf8))
        seed.eggs = [near, far, legacy]
        let game = RanchGame(defaults: db, now: now, saveKey: "nursery-rush", initialState: seed)
        precondition(game.incubationTime(for: .bacteria) == 120)
        precondition(game.incubationTime(for: .invisible) == 14_400)
        precondition(near.rushPrice(at: now) == 2 && near.rushPrice(at: near.hatchAt) == 0)
        precondition(!game.rushHatch(far.id, upTo: 16) && !game.rushHatch(near.id, upTo: 1))
        precondition(game.state.diamonds == 8)
        game.tick(at: now.addingTimeInterval(2))
        precondition(game.rushHatch(near.id, upTo: 2))
        precondition(game.state.diamonds == 7 && game.farm.broods == 1 && game.localEggs.map(\.id) == [legacy.id])
        precondition(game.takeHatches().values.first == parents)
        precondition(!game.rushHatch(near.id, upTo: 2))
        let reloaded = RanchGame(defaults: db, now: game.now, saveKey: game.saveKey)
        precondition(reloaded.state.diamonds == 7 && reloaded.farm.broods == 1)
        precondition(reloaded.state.eggs.map(\.id) == [far.id, legacy.id])
        reloaded.resume(at: far.hatchAt)
        precondition(reloaded.state.molds.contains { $0.kind == .invisible && $0.home == .dream })
        precondition(reloaded.farm(on: .dream).broods == 1 && reloaded.state.diamonds == 8)

        seed.eggs = [near]
        seed.diamonds = 0
        seed.upgrades[.incubator] = 1
        let upgraded = RanchGame(defaults: db, now: now, saveKey: "incubator-upgrade", initialState: seed)
        precondition(upgraded.incubationTime(for: .invisible) < 14_400)
        precondition(!upgraded.rushHatch(near.id, upTo: 2) && upgraded.localEggs.first?.id == near.id)

        seed.diamonds = 2
        seed.discovered = [.slime]
        seed.homesteads = [.cave: Homestead(buildings: [.trough: 1, .lodge: 1], fedUntil: now.addingTimeInterval(600))]
        let nursery = RanchGame(defaults: db, now: now, saveKey: "immediate-pairing", initialState: seed)
        precondition(!nursery.availableParents(for: .virus) && nursery.unseenPairings.isEmpty)
        precondition(nursery.rushHatch(near.id, upTo: 2))
        precondition(nursery.state.pendingDiscoveries == [MoldDiscovery(kind: .bacteria, source: .hatched)])
        precondition(nursery.residents.contains { $0.kind == .bacteria && $0.juvenile(at: now) })
        let fresh = Set(nursery.unseenPairings)
        precondition(fresh.contains(.virus) && nursery.canIncubate(.virus))
        precondition(nursery.nurseryRecipes(highlighting: fresh).prefix(fresh.count).contains { $0.kind == .virus })
        nursery.incubate(.virus)
        precondition(nursery.localEggs.map(\.kind) == [.virus] && !nursery.canIncubate(.virus))
        precondition(!nursery.state.discovered.contains(.virus))
    }

    @MainActor static func checkGuideAndSecrets(_ db: UserDefaults) throws {
        let now = Date()
        let library = RanchLibrary(defaults:db)
        library.newGame()
        let g = library.game
        g.saveKeeper(KeeperAppearance(),at:now)
        precondition(g.rabbitStep == .walk)
        let marker = g.state.habitat.trail.markers[0]
        let startingSpores = g.state.spores
        g.read(marker)
        precondition(g.expedition.notes.isEmpty && g.state.spores == startingSpores)
        g.walkedWithRabbit()
        precondition(g.rabbitStep == .find)
        let wildlife = Habitat.cave.trail.wildlife.filter { $0.area == 0 }
        let slime = wildlife.first { $0.kind == .slime }!
        precondition(g.catchMold(slime) && g.rabbitStep == .home)
        g.deliverCatch()
        precondition(g.rabbitStep == .garden && g.state.spores == startingSpores + 24)
        var stuck = g.state
        stuck.rabbit?.settled = false
        let recovered = RanchGame(defaults:db,now:now,saveKey:"first-slime",initialState:stuck)
        precondition(recovered.rabbitStep == .garden)
        let balance = g.state.spores
        g.deliverCatch()
        precondition(balance == g.state.spores)
        g.build(.plot); precondition(g.rabbitStep == .plant)
        g.tendGarden(); precondition(g.rabbitStep == .trough)
        g.build(.trough); precondition(g.rabbitStep == .feed)
        g.feedHerd(); precondition(g.rabbitStep == .lodge)
        g.build(.lodge); precondition(g.rabbitStep == .findParent && g.missingStarterParent == .cave)
        let cave = wildlife.first { $0.kind == .cave }!
        let beforeParent = g.state.spores
        precondition(g.catchMold(cave) && g.rabbitStep == .home)
        g.deliverCatch()
        precondition(g.rabbitStep == .nursery && g.canIncubate(.bacteria) && g.state.spores == beforeParent)
        g.incubate(.bacteria); precondition(g.rabbitStep == .hatching)
        let reload = RanchGame(defaults:db,now:now,saveKey:g.saveKey)
        precondition(reload.rabbitStep == .hatching)
        library.newGame()
        library.game.saveKeeper(KeeperAppearance(),at:now)
        precondition(library.game.rabbitStep == .walk && library.game.finds.visited.isEmpty)
        precondition(library.game.catchMold(cave) && library.game.rabbitStep == .home)
        library.game.deliverCatch()
        precondition(library.game.rabbitStep == .garden)
        reload.tick(at:now.addingTimeInterval(26))
        precondition(reload.rabbitStep == .farewell && reload.state.discovered.contains(.bacteria))
        reload.finishRabbitWalkthrough()
        precondition(reload.rabbitStep == nil)
        let beforeNote = reload.state.spores
        reload.read(marker)
        reload.read(marker)
        precondition(reload.expedition.notes.contains(marker.id) && reload.state.spores == beforeNote + 30)
        var json = try JSONSerialization.jsonObject(with:JSONEncoder().encode(reload.state)) as! [String:Any]
        json.removeValue(forKey:"rabbit")
        let old = try JSONDecoder().decode(RanchSave.self,from:JSONSerialization.data(withJSONObject:json))
        precondition(RanchGame(defaults:db,now:now,saveKey:"old-rabbit",initialState:old).rabbitStep == nil)
        var ready = reload.state
        ready.homesteads?[.cave]?.delivered=5; ready.homesteads?[.cave]?.broods=2; ready.spores=511
        let port = RanchGame(defaults:db,now:now,saveKey:"port",initialState:ready)
        precondition(port.rabbitTip == .ship)
        port.showRabbitTip(.ship)
        precondition(port.rabbitTip == .ship && port.rabbit.tips.contains(.ship))
        port.dismissRabbitTip(.ship)
        precondition(port.rabbitTip != .ship)
        checkFirstWormLesson(db,now:now)
        precondition(Set(Habitat.allCases.map { $0.secret.kind }).count == Habitat.allCases.count)
        let regions = Dictionary(grouping:Habitat.allCases) { $0.secret.area }
        precondition(regions.count >= 6 && regions.values.allSatisfy { $0.count*2 < Habitat.allCases.count })
        let gated = Habitat.allCases.filter { !$0.trail.access(to:$0.secret.area,gates:[]) }
        precondition(!gated.isEmpty && gated.count < Habitat.allCases.count)
        for h in Habitat.allCases {
            checkHideawayFloor(h)
            var seed = RanchSave()
            seed.expedition = ExpeditionSave(routes:Set(Habitat.allCases))
            seed.habitat=h
            let map=h.trail, key="secret."+h.rawValue
            let game=RanchGame(defaults:db,now:now,saveKey:key,initialState:seed)
            precondition(h.secret.kind.isSecret && h.secret.kind.wildHome == nil && h.secret.kind.entry.parents.isEmpty)
            let entrance = map.secretEntrance!, area = map.areas[entrance.area]
            let point = entrance.point
            precondition(map.area(at:point).id == entrance.area && !map.inPasture(point,level:RanchGame.maxPastureLevel,inset:-1.5))
            precondition(area.contains(point,inset:0.55) && area.contains(entrance.approach,inset:0.55))
            precondition(entrance.canEnter(from:entrance.approach) && !entrance.canEnter(from:entrance.back))
            precondition(!entrance.canEnter(from:point+(entrance.approach-point)*2))
            let grade=TrailPoint(area.elevation(at:point+[0.15,0])-area.elevation(at:point-[0.15,0]),
                                 area.elevation(at:point+[0,0.15])-area.elevation(at:point-[0,0.15])) / (0.30*entrance.metric)
            precondition(simd_length(grade) < 0.60, "Steep threshold on \(h)")
            precondition(map.markers[1].passage.contains(area.name))
            precondition(!map.markers[0].passage.contains(h.secret.hint) && map.markers[1].passage.contains(h.secret.hint))
            let gates = Set(map.areas.map { map.gateID($0.id) })
            var walked = map.start
            for stop in map.route(from:walked,to:entrance.approach) {
                let leg = TrailNavigation.leg(from:walked,to:stop) { map.height(at:$0,gates:gates) != nil }
                guard let last = leg.last else { preconditionFailure("No approach for \(h)") }
                walked = last
            }
            precondition(entrance.canEnter(from:walked))
            precondition(!game.openSecretCache(h) && !game.catchSecretMold(h))
            if !map.access(to:h.secret.area,gates:game.expedition.gates) { precondition(!game.enterSecret(h)) }
            seed.expedition=ExpeditionSave(routes:Set(Habitat.allCases))
            seed.expedition?.gates=gates
            let inside=RanchGame(defaults:db,now:now,saveKey:key,initialState:seed)
            precondition(inside.enterSecret(h))
            let before=inside.state.spores
            inside.leaveSecret()
            precondition(!inside.openSecretCache(h) && !inside.catchSecretMold(h))
            precondition(inside.enterSecret(h) && inside.openSecretCache(h) && inside.state.spores == before+Double(h.secret.spores))
            precondition(inside.catchSecretMold(h) && inside.netCount == 1 && inside.state.discovered.contains(h.secret.kind))
            precondition(inside.state.pendingDiscoveries == [MoldDiscovery(kind: h.secret.kind, source: .caught)])
            let loaded=RanchGame(defaults:db,now:now,saveKey:key)
            precondition(loaded.state.discovered.contains(h.secret.kind) && loaded.netCount == 1)
            precondition(loaded.enterSecret(h) && !loaded.openSecretCache(h) && !loaded.catchSecretMold(h))
            precondition(loaded.deliverCatch().first?.kind == h.secret.kind && loaded.state.discovered.contains(h.secret.kind))
        }
    }

    static func checkHideawayFloor(_ home: Habitat) {
        let floor=home.hideawayLayout
        let stops=HideawayPlace.allCases.map { floor.landing(for:$0) }
        for place in HideawayPlace.allCases {
            let at=floor.position(of:place), row=floor.section(at:at.z)
            precondition(at.x > row.left && at.x < row.right && abs(at.y-row.height) < 0.001)
        }
        for start in stops {
            for end in stops {
                var previous=start
                for point in floor.route(from:start,to:end) {
                    for i in 0...12 {
                        let p=previous+(point-previous)*Float(i)/12
                        let row=floor.section(at:p.z)
                        precondition(p.x >= row.left && p.x <= row.right && abs(p.y-row.height)<0.001)
                    }
                    previous=point
                }
                precondition(previous == end)
            }
        }
    }

    @MainActor static func trailChecks(db: UserDefaults, now: Date) throws {
        var seed = RanchSave()
        seed.spores = 800
        seed.upgrades[.sentry] = 1
        let g = RanchGame(defaults:db,now:now,saveKey:"sentries",initialState:seed)
        let map = g.state.habitat.trail, before = g.state.spores
        precondition(g.placementIssue(at:map.start,in:map,packed:nil) == nil && g.state.spores == before)
        let firstPrice = g.pylonPrice
        precondition(g.deployPylon(at:map.start,in:map))
        let id = g.pylons(at:g.site)[0].id, paid = before-Double(firstPrice)
        let secondPrice = g.pylonPrice
        precondition(firstPrice == 50 && secondPrice == 63 && g.state.spores == paid)
        precondition(!g.deployPylon(at:map.start,in:map) && g.state.spores == paid)
        precondition(g.packSentry(id) && !g.packSentry(id) && g.pylons(at:g.site).isEmpty)
        let resumed = RanchGame(defaults:db,now:now,saveKey:"sentries")
        precondition(resumed.expedition.packedSentries == [id] && resumed.pylonPrice == secondPrice)
        resumed.purchase(.sentry)
        let balance = resumed.state.spores
        precondition(!resumed.deployPylon(at:map.start,in:Habitat.rift.trail,packed:id))
        precondition(resumed.deployPylon(at:map.start+[0,-2],in:map,packed:id))
        precondition(!resumed.deployPylon(at:map.start+[0,-7],in:map,packed:id))
        precondition(resumed.state.spores == balance && resumed.pylons(at:g.site).first?.id == id && resumed.pylons(at:g.site).first?.level == 2)
        resumed.tick(at:now.addingTimeInterval(91))
        let purse = resumed.state.spores, diamonds = resumed.state.diamonds
        let reward = resumed.captureFaerie()!
        precondition(reward >= 45 && resumed.state.spores == purse+reward && resumed.state.diamonds == diamonds && resumed.captureFaerie() == nil)

        for habitat in Habitat.allCases {
            let trail = habitat.trail
            let landmarks = trail.isletLandmarks()
            precondition(landmarks.map(\.area) == (trail.areas.filter(\.isCompact)+trail.outerIslets).map(\.id))
            for landmark in landmarks {
                let world = PlanetSurface.point(landmark.point,0)
                precondition(landmark.radius >= 0.3)
                precondition(trail.wildlife.allSatisfy { simd_distance(world,PlanetSurface.point($0.position,0)) >= landmark.radius+0.86 })
                guard case .land(let bank) = trail.surface(at:landmark.point,inset:0,accessible:{ _ in true }) else {
                    preconditionFailure("Submerged island landmark")
                }
                precondition(bank.id == landmark.area)
            }
            for area in trail.areas where area.isCompact {
                let nests = trail.wildlife.filter { $0.area == area.id }
                precondition((2...4).contains(nests.count))
                for (index,nest) in nests.enumerated() {
                    precondition(area.supportsWildMold(at:nest.position))
                    for other in nests.dropFirst(index+1) {
                        precondition(simd_distance(PlanetSurface.point(nest.position,0),PlanetSurface.point(other.position,0)) > 1.5)
                    }
                }
            }
            for crossing in trail.crossings {
                for (t,id,h) in [(Float(0),crossing.fromArea,crossing.startHeight),(1,crossing.area,crossing.endHeight)] {
                    for side: Float in [-0.5,0,0.5] {
                        let p = crossing.point(at:t,offset:side*crossing.width)
                        precondition(trail.areas[id].contains(p) && abs(trail.areas[id].elevation(at:p)-h) < 0.06)
                    }
                }
                for step in 0...20 {
                    let t = Float(step)/20
                    for side: Float in [-0.48,0,0.48] {
                        let p = crossing.point(at:t,offset:side*crossing.width)
                        for bank in trail.areas+trail.outerIslets where bank.contains(p) {
                            precondition(bank.elevation(at:p) <= crossing.height(at:t)+0.04)
                        }
                    }
                }
                for t: Float in [0.01,0.25,0.5,0.75,0.99] {
                    let p = crossing.point(at:t), half = crossing.width*0.5, h = crossing.height(at:t)
                    let left = PlanetSurface.point(crossing.point(at:t,offset:half),h)
                    let right = PlanetSurface.point(crossing.point(at:t,offset:-half),h)
                    let along = crossing.normal(at:t+0.002)-crossing.normal(at:t-0.002)
                    precondition(abs(simd_distance(left,right)-crossing.width)<0.003)
                    precondition(abs(simd_dot(simd_normalize(left-right),simd_normalize(along)))<0.002)
                    precondition(abs(crossing.lineProgress(p)-t)<0.0002)
                    for offset: Float in [-half+0.32,0,half-0.32] {
                        let q = crossing.point(at:t,offset:offset)
                        guard case .bridge(let bridge,_)? = trail.surface(at:q,accessible:{ _ in true }) else { preconditionFailure("Walkable deck") }
                        precondition(bridge.area == crossing.area)
                    }
                }
            }
        }
        for x: Float in [-85,-45,0,45,85] {
            let p = TrailPoint(x,8), metric = PlanetSurface.metric(at:p,height:1.8)
            for dir: TrailPoint in [[0,1],[1,0],simd_normalize([1,1])] {
                let step = p + dir*0.04/metric
                precondition(abs(simd_distance(PlanetSurface.point(p,1.8),PlanetSurface.point(step,1.8))-0.04)<0.00035)
            }
        }
        let hollow = map.areas[5]
        let lower = map.outerIslets[2]
        precondition(map.isletRegions[2] == hollow.id)
        let gates: Set<String> = []
        var crossedEdge = false
        for i in 0..<100 {
            let angle = Float(i)*2 * .pi/100
            let dir = TrailPoint(cos(angle),sin(angle))*hollow.radius*hollow.shoreline(angle)
            let start = hollow.center + dir*0.97, end = hollow.center + dir*1.11
            guard lower.contains(end), !hollow.contains(end) else { continue }
            crossedEdge = true
            for j in 0...16 { precondition(map.height(at:start+(end-start)*Float(j)/16,gates:gates) != nil) }
        }
        precondition(crossedEdge)
    }

    @MainActor static func checkRiftJourney(_ db: UserDefaults, start: Date) {
        let map = Habitat.rift.trail
        let summit = map.areas[TrailMap.riftSummit]
        let gate = map.gateID(TrailMap.riftSummit)
        let core = Set(MoldKind.allCases.filter(\.isCore))
        let routes = Set(Habitat.flightChart)
        let portal = PlanetSurface.point(map.riftPortal, summit.elevation(at: map.riftPortal))
        let up = PlanetSurface.normal(map.riftPortal)
        precondition(summit.elevation(at: map.riftPortal) > 12)
        let crossing = map.riftAscent!
        precondition(crossing.fromArea == 5 && abs(crossing.start.x) < 0.001 && abs(crossing.end.x) < 0.001)
        precondition(!map.crossings.contains { $0.fromArea == summit.id })
        precondition(map.riftPortal.x == map.start.x && map.riftPortal.y < crossing.end.y)
        let openGates: Set<String> = [gate]
        let lap = 2 * Float.pi * PlanetSurface.radius
        precondition((map.start.y - map.riftPortal.y) / lap > 0.80)
        let rearShore = TrailPoint(0, -137.5)
        precondition([rearShore, rearShore + [0, lap]].allSatisfy { map.height(at: $0, gates: openGates) == nil })
        var last = map.start
        for stop in map.route(from: map.start, to: map.riftPortal) {
            let leg = TrailNavigation.leg(from: last, to: stop) { map.height(at: $0, gates: openGates) != nil }
            precondition(leg.last == stop, "Missing route to \(stop) from \(last)")
            last = stop
        }
        precondition(last == map.riftPortal)
        let steps = 240
        var previous = crossing.end
        for step in 1...steps {
            let point = crossing.end + (map.riftPortal - crossing.end) * Float(step) / Float(steps)
            let height = map.height(at: point, gates: openGates)!
            let lastHeight = map.height(at: previous, gates: openGates)!
            let run = simd_length((point - previous) * PlanetSurface.metric(at: point, height: height))
            precondition((height - lastHeight) / run < 0.72, "Steep Rift approach at \(point)")
            previous = point
        }
        let side = map.riftPortal + [12.5, 0]
        precondition(simd_dot(portal - PlanetSurface.point(side, summit.elevation(at: side)), up) > 4)
        precondition(!map.onRiftCrown(crossing.end))
        let flank = summit.center + [5.6, 5.3]
        precondition(summit.contains(flank) && map.riftRockFace(at: flank) && map.height(at: flank, gates: openGates) == nil)
        precondition(map.wildlife.filter { $0.area == summit.id }.allSatisfy {
            map.height(at: $0.position, gates: openGates) != nil
        })

        precondition(map.markers.allSatisfy { $0.area != summit.id })
        for (i, point) in map.riftLandmarks.enumerated() {
            precondition(summit.contains(point, inset: 1.0) && map.onRiftCrown(point))
            let position = PlanetSurface.point(point, summit.elevation(at: point))
            if i != 0 { precondition(simd_distance(portal, position) > 5) }
            for offset: TrailPoint in [[0,0], [0.73,0], [-0.73,0], [0,0.73], [0,-0.73]] {
                let base = point + offset
                let ground = PlanetSurface.point(base, summit.elevation(at: base))
                precondition(abs(simd_dot(ground - portal, up)) < 0.04, "Unlevel prison footing at \(base)")
            }
            for other in map.riftLandmarks.dropFirst(i + 1) {
                precondition(simd_distance(position, PlanetSurface.point(other, summit.elevation(at: other))) > 3.0)
            }
        }

        for step in 0...240 {
            let point = TrailPoint(0, Float(step))
            precondition(HollowTerrain.canWalk(point) && !HollowTerrain.canWalk(point + [40, 0]))
            precondition(simd_distance(HollowTerrain.chart(HollowTerrain.point(point)), point) < 0.001)
        }
        precondition(HollowTerrain.canWalk(HollowTerrain.approach) && !HollowTerrain.canWalk(HollowTerrain.prison))

        var seed = RanchSave()
        seed.expedition = ExpeditionSave(routes: routes)
        seed.habitat = .rift
        seed.crystals = 150
        seed.lastUpdate = start
        var g = RanchGame(defaults: db, now: start, saveKey: "rift-journey", initialState: seed)
        precondition(!g.freeGuardian(0) && !g.enterRift() && !g.startChallenge())
        seed.expedition?.gates = [gate]
        g = RanchGame(defaults: db, now: start, saveKey: "rift-journey", initialState: seed)
        precondition(!g.freeGuardian(0) && g.state.crystals == 150)
        g.tick(at: start.addingTimeInterval(26))
        precondition(!g.activeWorms.isEmpty)
        g.setRiftCrown(true)
        g.tick(at: start.addingTimeInterval(70))
        precondition(g.activeWorms.isEmpty && g.wormWarningSeconds == nil)
        g.setRiftCrown(false)
        g.tick(at: start.addingTimeInterval(84))
        precondition(!g.activeWorms.isEmpty)
        seed.discovered = core
        seed.crystals = 99
        g = RanchGame(defaults: db, now: start, saveKey: "rift-journey", initialState: seed)
        precondition(!g.freeGuardian(0) && g.state.crystals == 99)

        seed.guardians = 8
        seed.godFreed = true
        seed.sealed = true
        seed.molds += [RanchMold(kind: .metaphase), RanchMold(kind: .god)]
        seed.discovered.formUnion([.metaphase, .god])
        seed.chapter = 8
        g = RanchGame(defaults: db, now: start, saveKey: "rift-journey", initialState: seed)
        precondition(g.state.crystals == 155 && g.riftJourney.released.isEmpty && g.state.chapter == 5)
        precondition(g.coreDiscovered == 83 && g.state.molds.count == 2 && !g.kingIsFree)
        g = RanchGame(defaults: db, now: start, saveKey: g.saveKey)
        precondition(g.state.crystals == 155)

        var run = g.state
        run.diamonds = 250
        run.offlineHarvest = .fivefold
        run.keeper = KeeperAppearance()
        run.purchaseToken = UUID()
        run.sporePurchases = [15, 24]
        for step in 0..<RiftJourney.guardianCount {
            // Complete each repeat expedition before exercising the next summit visit.
            run.discovered.formUnion(core)
            run.crystals = 135
            run.habitat = .rift
            run.expedition = ExpeditionSave(gates: [gate], planetCoordinates: true, routes: routes)
            run.upgrades[.laser] = 2
            g = RanchGame(defaults: db, now: start, saveKey: "rift-journey", initialState: run)
            let before = g.income / (1 + Double(g.riftJourney.bonusPercent) / 100)
            let index = 8 - step
            precondition(!g.canFreeGuardian(-1) && !g.canFreeGuardian(9))
            precondition(g.freeGuardian(index) && g.state.crystals == 35)
            precondition(g.riftJourney.released.count == step + 1 && g.state.discovered.contains(.metaphase))
            precondition(g.riftJourney.bonusPercent == 20 * (step + 1))
            precondition(abs(g.income - before * (1 + Double(step + 1) * 0.2)) < 0.0001)
            precondition(!g.freeGuardian(index) && !g.freeGuardian(0) && !g.enterRift())
            precondition(!g.state.molds.contains { $0.kind == .metaphase })
            g = RanchGame(defaults: db, now: start, saveKey: g.saveKey)
            precondition(g.riftJourney.pendingVision && !g.enterRift())
            g.acknowledgeRiftVision()
            let previous = g.riftJourney.runID
            precondition(g.enterRift())
            if step < 8 {
                precondition(g.state.habitat == .cave && g.expedition.routes == [.cave] && g.expedition.gates.isEmpty)
                precondition(g.state.discovered == [.slime, .metaphase] && g.state.upgrades.isEmpty && g.state.spores == 45)
                precondition(g.riftJourney.runID != previous && g.riftJourney.passage == .seeking)
                precondition(g.state.crystals == 35 && g.state.diamonds == 250 && g.offlineHarvest == .fivefold)
                precondition(g.state.purchaseToken == run.purchaseToken && g.state.sporePurchases == run.sporePurchases)
                precondition(g.state.keeper == run.keeper && !g.freeGuardian(0))
                g = RanchGame(defaults: db, now: start, saveKey: g.saveKey)
            }
            run = g.state
        }

        precondition(g.isInHollow && g.riftJourney.bonusPercent == 180 && !g.freeMoldKing())
        g.reachHollowCheckpoint(5)
        precondition(g.riftJourney.checkpoint == 0)
        for check in 1...RiftJourney.finalCheckpoint { g.reachHollowCheckpoint(check) }
        g = RanchGame(defaults: db, now: start, saveKey: g.saveKey)
        precondition(g.isInHollow && g.freeMoldKing() && g.kingIsFree && !g.freeMoldKing())
        precondition(g.state.discovered.contains(.god) && !g.state.molds.contains { $0.kind == .god })
        g.leaveHollow()
        precondition(!g.isInHollow && g.enterRift() && g.kingIsFree && g.isInHollow)
        precondition(g.startChallenge() && g.riftJourney.challenge && g.riftJourney.released.isEmpty)
        precondition(g.state.habitat == .cave && !g.isInHollow && g.state.diamonds == 250)
        precondition(g.moldDodgeChance(.slime) > MoldKind.slime.disposition.dodge)
        g.tick(at: start.addingTimeInterval(26))
        precondition(g.activeWorms.first?.size == .juvenile)
        print("Rift checks · nine releases · 180% bonus · Hollow checkpoint recovery · Challenge Mode")
    }

    // Each excursion nets two molds; care, transfers and recipe choices happen on the return.
    @MainActor static func campaign(db: UserDefaults, minutesPerCatch pace: Int) throws {
        let start = Date()
        var fresh = RanchSave(); fresh.lastUpdate = start
        let g = RanchGame(defaults:db,now:start,saveKey:"timing",initialState:fresh)
        g.endSession()
        var arrivals = [0], lastFlight = 0, finish: Int?
        for minute in 1...1_200 {
            g.tick(at:start.addingTimeInterval(Double(minute*60)))
            if minute.isMultiple(of:4), let worm = g.activeWorms.first {
                let damage = 1 + g.upgrade(.laser)
                for _ in 0..<((worm.health + damage - 1) / damage) { _ = g.hitWorm(worm.id) }
            }
            let map = g.state.habitat.trail
            if minute.isMultiple(of:pace) {
                let options = map.wildlife.filter { g.isAvailable($0) && map.access(to:$0.area,gates:g.expedition.gates) }
                let aboard = Set(g.expedition.net ?? [])
                let next = options.first { !g.state.discovered.contains($0.kind) && !aboard.contains($0.kind) }
                    ?? options[minute%max(1,options.count)]
                precondition(g.catchMold(next))
            }
            guard minute.isMultiple(of:2*pace) else { continue }
            g.deliverCatch()
            if g.canClaim { g.claimChapter() }
            for b in RanchBuilding.allCases where g.farm.level(b)==0 { g.build(b) }
            if g.farm.level(.plot)>0 { g.tendGarden(); if g.farm.harvestAt == nil { g.tendGarden() } }
            g.feedHerd()
            for crossing in map.crossings where map.areas[crossing.area].cost>0 && !g.expedition.gates.contains(map.gateID(crossing.area)) {
                if g.state.spores > Double(map.areas[crossing.area].cost)+90 { g.unlock(crossing,in:map) }
            }
            if g.state.spores > 1400 {
                for upgrade in [RanchUpgrade.laser,.sporeMill,.incubator,.spritz] where g.upgrade(upgrade)==0 { g.purchase(upgrade) }
            }
            if g.state.spores > 700 && g.farm.level(.lodge)<2 { g.build(.lodge) }
            if g.state.spores > 2200 && g.farm.level(.lodge)<3 { g.build(.lodge) }
            let recipes = MoldKind.allCases.filter { !$0.entry.parents.isEmpty && g.canBreed($0) }
            for _ in 0..<g.farm.level(.lodge) where g.localEggs.count < g.farm.level(.lodge) {
                let waiting = Set(g.state.eggs.map(\.kind))
                let possible = recipes.filter { g.availableParents(for:$0) || g.canTransferParents(for:$0) }
                let anotherInvisible = g.state.habitat == .rift && g.coreDiscovered == MoldKind.coreCount
                    && g.state.crystals < RiftJourney.crystalPrice && !waiting.contains(.invisible)
                    && possible.contains(.invisible)
                guard let kind = anotherInvisible ? .invisible : possible.first(where: {
                    !g.state.discovered.contains($0) && !waiting.contains($0)
                }) ?? possible.first else { break }
                g.transferParents(for:kind)
                g.incubate(kind)
            }
            if let next = g.nextPlanet, g.routeReady(next) {
                g.travel(to:next); arrivals.append(minute); lastFlight = minute
            }
            if g.state.habitat == .rift && g.coreDiscovered == MoldKind.coreCount {
                while let next = g.nextDiscovery { g.acknowledgeDiscovery(next) }
                if g.starfallReady { _ = g.landStarMold() }
                for gate in map.crossings where gate.area == TrailMap.riftSummit {
                    g.unlock(gate, in: map)
                }
                if g.canFreeGuardian(0) {
                    finish = minute
                    break
                }
            }
        }
        print("Catch every \(pace)m · planet arrivals \(arrivals) · final landing \(lastFlight)m · Rift ready at \(finish ?? -1)m · core guide \(g.coreDiscovered)/\(MoldKind.coreCount)")
        precondition(arrivals.count == Habitat.allCases.count && (360...720).contains(lastFlight) && finish != nil)
    }
}
