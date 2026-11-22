import SwiftUI

struct RanchMenuHeader: View {
    let title: String
    var subtitle: String? = nil
    let icon: RanchIcon
    let accent: Color
    var vista: String? = nil
    let close: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSize
    @ScaledMetric(relativeTo: .title) private var titleSize = 34.0
    private var showsEmblem: Bool { !typeSize.isAccessibilitySize && verticalSize != .compact }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: titleSize, weight: .heavy, design: .serif))
                    .tracking(-0.65)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RanchTheme.cream.opacity(0.84))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, showsEmblem ? 35 : 12)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, minHeight: showsEmblem ? 119 : 62, alignment: .bottomLeading)
            .padding(.leading, 17)
            .padding(.trailing, showsEmblem ? 115 : 60)

            Button(action: close) {
                RanchIcon.close.view(size: 20)
                    .frame(width: 44, height: 44)
                    .background(RanchTheme.base.opacity(0.9), in: .circle)
                    .overlay { Circle().strokeBorder(accent.opacity(0.35)).allowsHitTesting(false) }
            }
            .buttonStyle(RanchMenuPress())
            .accessibilityLabel(String(localized: "Close"))
            .padding(7)
        }
        .foregroundStyle(RanchTheme.cream)
        .background(alignment: .trailing) {
            GeometryReader { proxy in
                ZStack(alignment: .trailing) {
                    LinearGradient(colors: [RanchTheme.raised, RanchTheme.panel, RanchTheme.base],
                                   startPoint: .topTrailing, endPoint: .bottomLeading)
                    if let vista {
                        Image(decorative: vista)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                            .overlay {
                                LinearGradient(stops: [
                                    .init(color: RanchTheme.base.opacity(0.98), location: 0),
                                    .init(color: RanchTheme.base.opacity(0.85), location: 0.42),
                                    .init(color: RanchTheme.base.opacity(0.36), location: 1)
                                ], startPoint: .leading, endPoint: .trailing)
                            }
                    }
                    RadialGradient(colors: [accent.opacity(0.26), .clear],
                                   center: UnitPoint(x: 0.82, y: 0.7), startRadius: 5, endRadius: 148)
                    if showsEmblem {
                        RanchMenuEmblem(icon: icon, accent: accent)
                            .padding(.trailing, 22)
                            .padding(.top, 25)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .clipShape(.rect(cornerRadius: 19))
        .overlay {
            RoundedRectangle(cornerRadius: 19).strokeBorder(accent.opacity(0.38))
                .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomLeading) {
            Capsule().fill(accent.opacity(0.85)).frame(width: 42, height: 2)
                .padding(.leading, 17).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

private struct RanchMenuEmblem: View {
    let icon: RanchIcon
    let accent: Color

    var body: some View {
        ZStack {
            Circle().fill(RanchTheme.base.opacity(0.45))
                .overlay {
                    Circle().strokeBorder(accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                }
            Circle().strokeBorder(accent.opacity(0.24)).padding(6)
            icon.view(size: 63).rotationEffect(.degrees(-8))
                .shadow(color: RanchTheme.base.opacity(0.8), radius: 4, y: 4)
            Image(systemName: "sparkle").font(.system(size: 14, weight: .medium))
                .foregroundStyle(accent)
                .offset(x: 41, y: 18)
            Image(systemName: "sparkle").font(.system(size: 10, weight: .medium))
                .foregroundStyle(accent.opacity(0.8))
                .offset(x: -38, y: -23)
        }
        .frame(width: 88, height: 88)
        .accessibilityHidden(true)
    }
}

struct RanchMenuBackdrop: View {
    let accent: Color

    var body: some View {
        ZStack {
            RanchTheme.base
            RadialGradient(colors: [accent.opacity(0.12), .clear],
                           center: .topTrailing, startRadius: 12, endRadius: 400)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct RanchMenuPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.76 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
    }
}

extension View {
    func ranchMenuCard(_ accent: Color, highlighted: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15)
        return background {
            shape.fill(RanchTheme.panel)
                .overlay {
                    shape.fill(.linearGradient(colors: [accent.opacity(highlighted ? 0.19 : 0.09), .clear],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                }
        }
        .overlay {
            shape.strokeBorder(accent.opacity(highlighted ? 0.64 : 0.22))
                .allowsHitTesting(false)
        }
    }
}

extension RanchPanel {
    var menuAccent: Color {
        switch self {
        case .care: RanchTheme.mint
        case .nursery: RanchTheme.pink
        case .guide: Color(pigment(0xB7DDA5))
        case .workshop: Color(pigment(0xF4B37F))
        case .journal: RanchTheme.honey
        case .map, .shop: Color(pigment(0xA6DDE8))
        case .settings: RanchTheme.muted
        }
    }

    var menuIcon: RanchIcon {
        switch self {
        case .care: .ranch
        case .nursery: .incubator
        case .guide: .guide
        case .workshop: .workshop
        case .journal: .journal
        case .map: .trailMarker
        case .settings: .settings
        case .shop: .diamond
        }
    }
}

struct RanchSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack {
                configuration.label
                Spacer()
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? RanchTheme.mint.opacity(0.24) : RanchTheme.base)
                        .overlay { Capsule().strokeBorder(configuration.isOn ? RanchTheme.mint : RanchTheme.line) }
                    Circle().fill(configuration.isOn ? RanchTheme.mint : RanchTheme.muted)
                        .overlay {
                            Image(systemName: configuration.isOn ? "checkmark" : "minus")
                                .font(.system(size: 11, weight:.black)).foregroundStyle(RanchTheme.base)
                        }
                        .frame(width:22,height:22).padding(4)
                }
                .frame(width:50,height:30)
            }
            .frame(minHeight:44).contentShape(.rect)
        }
        .buttonStyle(RanchMenuPress())
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}
