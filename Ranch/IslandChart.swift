import SwiftUI

struct IslandChart: View {
    let map: TrailMap
    let gates: Set<String>
    var player: TrailPoint?

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text(map.name).font(RanchTheme.title(19))
            Canvas { context,size in
                let low = map.areas.reduce(TrailPoint(repeating: .infinity)) { minPoint($0,$1.center-$1.radius) }
                let high = map.areas.reduce(TrailPoint(repeating: -.infinity)) { maxPoint($0,$1.center+$1.radius) }
                let scale = min((size.width-12)/CGFloat(high.x-low.x),(size.height-12)/CGFloat(high.y-low.y))
                func at(_ p: TrailPoint) -> CGPoint {
                    .init(x:size.width/2+CGFloat(p.x-(low.x+high.x)/2)*scale,
                          y:size.height/2+CGFloat(p.y-(low.y+high.y)/2)*scale)
                }
                for c in map.crossings {
                    var trail = Path()
                    trail.move(to:at(c.start)); trail.addLine(to:at(c.end))
                    context.stroke(trail,with:.color(map.access(to:c.area,gates:gates) ? RanchTheme.honey : RanchTheme.muted),lineWidth:3)
                }
                for area in map.areas {
                    let center = at(area.center)
                    let rx = CGFloat(area.radius.x)*scale, ry = CGFloat(area.radius.y)*scale
                    let ellipse = Path(ellipseIn:.init(x:center.x-rx,y:center.y-ry,width:rx*2,height:ry*2))
                    let open = map.access(to:area.id,gates:gates)
                    context.fill(ellipse,with:.color(open ? RanchTheme.mint.opacity(0.25+Double(area.height)*0.009) : RanchTheme.muted.opacity(0.16)))
                    context.stroke(ellipse,with:.color(open ? RanchTheme.mint : RanchTheme.muted),lineWidth:1)
                    let label = context.resolve(Text(area.name)
                        .font(.system(size:8.5,weight:.bold,design:.rounded))
                        .foregroundColor(.white))
                    context.draw(label, in: CGRect(x:center.x-rx, y:center.y-ry, width:2*rx, height:2*ry))
                }
                let ranch = at(TrailMap.ranchCenter)
                context.draw(RanchIcon.ranch.image, in: CGRect(x: ranch.x-10, y: ranch.y-10, width: 20, height: 20))
                if let player {
                    let p = at(player)
                    let dot = Path(ellipseIn:.init(x:p.x-3.5,y:p.y-3.5,width:7,height:7))
                    context.fill(dot,with:.color(RanchTheme.honey)); context.stroke(dot,with:.color(.white),lineWidth:1)
                }
            }.frame(height:210).foregroundStyle(RanchTheme.honey)
            Text(String(localized: "Your ranch is on the south shore. Follow the north trail to the summit.")).font(RanchTheme.body(12))
        }.padding(14).ranchCard()
    }

    private func minPoint(_ a: TrailPoint,_ b: TrailPoint) -> TrailPoint { [min(a.x,b.x),min(a.y,b.y)] }
    private func maxPoint(_ a: TrailPoint,_ b: TrailPoint) -> TrailPoint { [max(a.x,b.x),max(a.y,b.y)] }
}
