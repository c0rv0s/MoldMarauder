import SwiftUI

/// Pip's portrait is drawn at the card's resolution, including at larger text sizes.
private struct PipPortrait: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x:size.width/84,y:size.height/92)
            func shade(_ n: UInt32) -> Color { Color(pigment(n)) }
            func oval(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ color: UInt32) {
                ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)),with:.color(shade(color)))
            }
            func paint(_ color: UInt32, edge: Bool = false,_ draw: (inout Path)->Void) {
                var path = Path(); draw(&path); path.closeSubpath()
                ctx.fill(path,with:.color(shade(color)))
                if edge { ctx.stroke(path,with:.color(shade(0x513D46)),style:StrokeStyle(lineWidth:1.9,lineJoin:.round)) }
            }
            oval(3,14,76,76,0x486459)
            oval(8,20,66,68,0x638273)
            // Ears, with one folded forward at its tip.
            paint(0xE6C7A9,edge:true) { p in
                p.move(to:.init(x:25,y:49)); p.addQuadCurve(to:.init(x:15,y:8),control:.init(x:11,y:24))
                p.addQuadCurve(to:.init(x:29,y:11),control:.init(x:20,y:-1))
                p.addQuadCurve(to:.init(x:39,y:43),control:.init(x:38,y:25))
            }
            paint(0xE8A9A5) { p in
                p.move(to:.init(x:27,y:39)); p.addQuadCurve(to:.init(x:18,y:11),control:.init(x:18,y:24))
                p.addQuadCurve(to:.init(x:32,y:38),control:.init(x:28,y:11))
            }
            paint(0xF6DABC,edge:true) { p in
                p.move(to:.init(x:43,y:43)); p.addQuadCurve(to:.init(x:54,y:5),control:.init(x:43,y:18))
                p.addQuadCurve(to:.init(x:71,y:13),control:.init(x:65,y:-1))
                p.addQuadCurve(to:.init(x:58,y:27),control:.init(x:69,y:22))
                p.addLine(to:.init(x:55,y:45))
            }
            paint(0xDB9C99) { p in
                p.move(to:.init(x:49,y:38)); p.addQuadCurve(to:.init(x:57,y:10),control:.init(x:50,y:20))
                p.addQuadCurve(to:.init(x:61,y:16),control:.init(x:64,y:7))
            }
            oval(19,69,49,22,0x43584F)
            oval(19,40,47,38,0xF4D8B9)
            oval(16,53,20,16,0xF4D8B9); oval(51,53,18,16,0xF4D8B9)
            oval(25,61,28,14,0xFFEBD2); oval(43,60,18,13,0xFFEBD2)
            for x in [30,50] as [CGFloat] {
                oval(x,51,5.5,8,0x382E38); oval(x+0.8,51.7,2,2,0xFFF5D9)
            }
            oval(22,60,8,4,0xE7AAA0); oval(55,59,7,4,0xE7AAA0)
            paint(0x865253) { p in p.move(to:.init(x:39,y:61)); p.addQuadCurve(to:.init(x:47,y:61),control:.init(x:42,y:58)); p.addQuadCurve(to:.init(x:43,y:65),control:.init(x:46,y:64)) }
            var mouth = Path(); mouth.move(to:.init(x:43,y:65)); mouth.addQuadCurve(to:.init(x:47,y:67),control:.init(x:44,y:69))
            ctx.stroke(mouth,with:.color(shade(0x72545A)),lineWidth:1.5)
            paint(0xD98D54,edge:true) { p in p.move(to:.init(x:23,y:70)); p.addQuadCurve(to:.init(x:61,y:70),control:.init(x:43,y:77)); p.addLine(to:.init(x:53,y:80)); p.addLine(to:.init(x:37,y:85)); p.addLine(to:.init(x:30,y:77)) }
            oval(46,75,6,5,0xFFE098)
            paint(0x779B7A,edge:true) { p in p.move(to:.init(x:15,y:47)); p.addQuadCurve(to:.init(x:53,y:35),control:.init(x:23,y:22)); p.addQuadCurve(to:.init(x:65,y:44),control:.init(x:61,y:36)); p.addQuadCurve(to:.init(x:15,y:47),control:.init(x:39,y:42)) }
            oval(18,42,45,5,0x4F7061); oval(23,37,5,5,0xF7CE79)
        }
        .accessibilityHidden(true)
    }
}

struct RabbitCard: View {
    let text: String
    var reply: String? = nil
    var action: (() -> Void)? = nil
    @ScaledMetric(relativeTo:.body) private var fontSize: CGFloat = 15
    var body: some View {
        HStack(alignment:.center,spacing:10) {
            PipPortrait().frame(width:62,height:68)
            VStack(alignment:.leading,spacing:4) {
                Text(String(localized: "Pip")).font(RanchTheme.title(15)).foregroundStyle(RanchTheme.honey)
                Text(text).font(RanchTheme.body(min(fontSize,24))).foregroundStyle(RanchTheme.cream)
                    .fixedSize(horizontal:false,vertical:true)
                if let reply, let action {
                    Button(reply,action:action).font(RanchTheme.body(14,weight:.heavy))
                        .foregroundStyle(RanchTheme.mint).frame(minHeight:36)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
        .padding(.horizontal,12).padding(.vertical,9).frame(maxWidth:430)
        .background(RanchTheme.panel,in:.rect(cornerRadius:18))
        .overlay { RoundedRectangle(cornerRadius:18).strokeBorder(RanchTheme.honey.opacity(0.62)).allowsHitTesting(false) }
        .shadow(color:.black.opacity(0.22),radius:5,y:3)
    }
}

struct RabbitTipCard: View {
    let game: RanchGame
    let tip: RabbitTip
    var reply: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        RabbitCard(text:message,reply:reply) {
            action?()
            game.dismissRabbitTip(tip)
        }
        .onAppear { game.showRabbitTip(tip) }
        .onDisappear { game.dismissRabbitTip(tip) }
        .id(tip)
    }

    private var message: String {
        if tip == .ship, let destination = game.readyDestination {
            return String(localized: "The ship is ready for \(destination.trail.name)! Meet me by the nursery and tap Launch to fly there.")
        }
        return tip.line
    }
}

extension RabbitStep {
    var careBuilding: RanchBuilding? {
        switch self { case .garden,.plant: .plot; case .trough,.feed: .trough; case .lodge: .lodge; default: nil }
    }

    var reply: String {
        switch self {
        case .walk: String(localized: "Walk to the arrow")
        case .find: String(localized: "Catch a mold")
        case .findParent: String(localized: "Find the missing mold")
        case .garden,.plant: String(localized: "Show me the garden")
        case .trough,.feed: String(localized: "Show me the feed trough")
        case .lodge: String(localized: "Show me the lodge site")
        case .nursery: String(localized: "Where’s the nursery?")
        default: String(localized: "Show me")
        }
    }

    @MainActor func line(_ game: RanchGame, panel: RanchPanel? = nil) -> String {
        if panel != nil && (self == .walk || self == .find || self == .home) {
            return String(localized: "Close this menu to get back to the trail.")
        }
        if panel == .nursery && careBuilding != nil { return String(localized: "Close the nursery, then tap the spot under the gold arrow.") }
        return switch self {
        case .walk: String(localized: "Let’s catch your first mold! Tap the ground under the gold arrow to walk there. You can also drag to steer.")
        case .find: String(localized: "Tap any wild mold to catch it with your net.")
        case .home: String(localized: "Tap the house at the bottom left to bring your mold home. At the ranch, it earns spores you can spend.")
        case .garden: panel == .care ? String(localized: "Tap Build next to Forage garden. Your first garden is free.") : String(localized: "Tap the spot under the gold arrow to build a garden. We’ll grow clover there for your molds.")
        case .plant: panel == .care ? String(localized: "Tap Sow clover to plant food for your molds.") : String(localized: "Tap your garden to plant clover.")
        case .trough: panel == .care ? String(localized: "Tap Build next to Feed trough. I brought clover for your herd’s first meal.") : String(localized: "Tap the spot under the gold arrow to build a feed trough. This is where your molds eat.")
        case .feed: panel == .care ? (game.farm.feed >= game.mealSize ? String(localized: "Tap Feed herd to give your molds clover.") : String(localized: "If the garden is empty, tap Sow clover. When it’s ready, tap Gather clover, then Feed herd.")) : String(localized: "Tap the feed trough to give your molds clover.")
        case .lodge: panel == .care ? String(localized: "Tap Build next to Sleeping lodge. Your molds need a lodge and a meal before they can have an egg.") : String(localized: "Tap the spot under the gold arrow to build a sleeping lodge for your molds.")
        case .findParent:
            if let kind = game.missingStarterParent {
                if panel != nil { String(localized: "Close this panel, then catch a \(kind.entry.name) for your first egg.") }
                else { String(localized: "Your first egg needs a \(kind.entry.name). Catch one and bring it home.") }
            } else { String(localized: "Tap the nursery to start your first egg.") }
        case .nursery:
            if panel == .care { String(localized: "Close this menu, then tap the nursery under the gold arrow.") }
            else if panel == .nursery { String(localized: "Find \(MoldKind.slime.entry.shortName) + \(MoldKind.cave.entry.shortName). Tap the price beside that pair to spend spores and start your first egg.") }
            else { String(localized: "Tap the nursery under the gold arrow to pair \(MoldKind.slime.entry.name) with \(MoldKind.cave.entry.name) for your first egg.") }
        case .hatching: String(localized: "Your egg will hatch on its own. Go explore! You can check the timer in the nursery.")
        case .farewell: String(localized: "Your first egg hatched! Try a different pair of parents to hatch a different mold. I’ll see you out on the trail.")
        }
    }
}

extension RabbitTip {
    var line: String {
        switch self {
        case .ship: String(localized: "Ready for a new planet? Tap the ship beside the nursery. Tap Launch next to the new planet to pay the fare in spores and fly there.")
        case .worm: String(localized: "Worms eat molds. Tap a worm to shoot it. Back away if it gets close. Each bite costs you a heart.")
        case .faerie: String(localized: "Tap the yellow faerie for spores. Every third catch adds a diamond. Your first catch each day drops a pod. After that, each catch has a 3% chance to drop one.")
        case .trailGate: String(localized: "Tap Spend to pay for this gate with spores. Once you open it, it stays open.")
        case .sentry: String(localized: "Sentries shoot worms for you. Tap the sentry button, tap the ground, then tap Place here. To move a sentry, tap it and choose Pick up sentry.")
        case .stray: String(localized: "One of your molds escaped! Tap the mold just outside the pasture fence, then tap the house to bring it home.")
        case .dream: String(localized: "The Time Prisons on Dream are empty. Look for the Guardians on Seamwatch Crown, the high mountain on the next planet.")
        case .rift: String(localized: "Climb Seamwatch Crown and tap a purple crystal. With all 83 core species and 100 phase crystals, you can break one Guardian free. Hatch Invisible Molds for 12 crystals each.")
        case .harvest: String(localized: "Your clover is ready! Tap the garden, then Gather clover. Tap Sow clover to grow more.")
        case .workshop: String(localized: "Your spore balance can cover a tool upgrade. Tap your pack at the bottom right, then Workshop.")
        case .deathRay: String(localized: "Tap the Death Ray button near your pack to clear all the worms here. It takes 90 seconds to recharge.")
        case .transfer: String(localized: "If a parent mold lives on another planet, tap Bring parents next to its recipe in the nursery. The parent moves to this ranch.")
        case .journal: String(localized: "You finished a chapter! Open your field pack, tap Ranch journal, then tap Claim to collect your reward.")
        case .hideaway: String(localized: "You found a hideaway! Tap the gold pile for spores. Tap the mold to catch it, then tap the arch to leave.")
        }
    }
}

private extension RabbitTip {
    var title: String {
        switch self {
        case .ship: String(localized: "Flying to another planet")
        case .worm: String(localized: "Zapping worms")
        case .faerie: String(localized: "Catching faeries")
        case .trailGate: String(localized: "Opening trail gates")
        case .sentry: String(localized: "Placing and moving sentries")
        case .stray: String(localized: "Catching an escaped mold")
        case .dream: String(localized: "The empty court")
        case .rift: String(localized: "Freeing a Guardian")
        case .journal: String(localized: "Claiming journal rewards")
        case .harvest: String(localized: "Gathering clover")
        case .workshop: String(localized: "Upgrading equipment")
        case .deathRay: String(localized: "Firing the Death Ray")
        case .transfer: String(localized: "Moving parents to another ranch")
        case .hideaway: String(localized: "Exploring a hideaway")
        }
    }
}

struct PipHelp: View {
    let offlineEarnings: String
    let back: () -> Void

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Button(action:back) { Label(String(localized: "Settings"),systemImage:"chevron.backward") }
                .font(RanchTheme.body(15)).foregroundStyle(RanchTheme.honey).frame(minHeight:44)
                .accessibilityLabel(String(localized: "Back to Settings"))
            HStack(spacing:12) {
                PipPortrait().frame(width:44,height:48)
                Text(String(localized: "Pip’s help")).font(RanchTheme.title(28)).accessibilityAddTraits(.isHeader)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:8) {
                    section(String(localized: "Getting started"))
                    lesson(String(localized: "Walking and exploring"),String(localized: "Tap the ground to walk there, or drag to steer. During your first lesson, follow my gold arrow."))
                    lesson(String(localized: "Finding and catching molds"),String(localized: "Tap a wild mold to catch it. If you see leaves, coral, or a patch of ground shaking, tap that spot first. Then tap the mold when it comes out."))
                    lesson(String(localized: "Bringing catches home"),String(localized: "Tap the house at the bottom left to walk home. When you reach the pasture, the molds you caught hop out and join your herd."))
                    lesson(String(localized: "Planting a forage garden"),String(localized: "At the ranch, tap a building site. Tap Build next to Forage garden, then Sow clover. When the clover is ready, tap Gather clover."))
                    lesson(String(localized: "Feeding and sheltering the herd"),String(localized: "Build the feed trough, then tap Feed herd to give your molds clover. Build a sleeping lodge so your fed molds can have eggs."))
                    lesson(String(localized: "Breeding and hatching"),String(localized: "In the nursery, find \(MoldKind.slime.entry.shortName) + \(MoldKind.cave.entry.shortName) for your first egg. Tap the price beside the pair to pay in spores. The egg hatches when its timer runs out."))
                    lesson(String(localized: "Saving and earning spores"), offlineEarnings)
                    section(String(localized: "Trail and ranch tips"))
                    ForEach(RabbitTip.allCases.sorted { $0.title < $1.title },id:\.self) { tip in
                        lesson(tip.title,tip.line)
                    }
                }
                .padding(.bottom,20)
            }
        }
        .padding(.horizontal,19).padding(.top,10)
        .accessibilityAction(.escape,back)
    }

    private func section(_ title: String) -> some View {
        Text(title).font(RanchTheme.title(18)).padding(.top,12).accessibilityAddTraits(.isHeader)
    }

    private func lesson(_ title: String,_ text: String) -> some View {
        DisclosureGroup {
            Text(text).font(RanchTheme.body(15)).foregroundStyle(RanchTheme.cream)
                .frame(maxWidth:.infinity,alignment:.leading).padding(.top,6)
        } label: {
            Text(title).font(RanchTheme.body(16,weight:.bold)).frame(minHeight:32,alignment:.leading)
        }
        .tint(RanchTheme.honey).padding(.horizontal,13).padding(.vertical,7).ranchCard()
    }
}

extension View {
    func pipHighlight(_ highlighted: Bool) -> some View {
        overlay {
            if highlighted {
                RoundedRectangle(cornerRadius:12).strokeBorder(RanchTheme.honey,lineWidth:2)
                    .padding(-2).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
