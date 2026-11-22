import SwiftUI

struct RanchFieldPack: View {
    let rewardReady: Bool
    let close: () -> Void
    let open: (RanchPanel) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ViewThatFits(in: .vertical) {
            contents.fixedSize(horizontal: false, vertical: true)
            ScrollView { contents }
        }
        .frame(maxWidth: 332)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(.linearGradient(colors: [Color(pigment(0x604139)), Color(pigment(0x39252A))],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.48), radius: 15, y: 8)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 24).strokeBorder(RanchTheme.honey.opacity(0.36))
                .overlay {
                    RoundedRectangle(cornerRadius: 19)
                        .strokeBorder(RanchTheme.honey.opacity(0.42), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .padding(5)
                }
                .allowsHitTesting(false)
        }
        .foregroundStyle(RanchTheme.cream)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var contents: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                RanchIcon.pack.view(size: 29).rotationEffect(.degrees(-10))
                Text("Field pack")
                    .font(.system(.title2, design: .serif, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button(action: close) {
                    RanchIcon.close.view(size: 18).frame(width: 44, height: 44)
                        .background(RanchTheme.base.opacity(0.74), in: .circle)
                        .overlay { Circle().strokeBorder(RanchTheme.honey.opacity(0.3)).allowsHitTesting(false) }
                }
                .buttonStyle(RanchMenuPress())
                .accessibilityLabel(String(localized: "Close field pack"))
            }
            .padding(.leading, 4)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 220 : 124), spacing: 8)], spacing: 8) {
                pocket(String(localized: "Ranch buildings"), panel: .care)
                pocket(String(localized: "Ranch journal"), panel: .journal, reward: rewardReady)
                pocket(String(localized: "Field guide"), panel: .guide)
                pocket(String(localized: "Workshop"), panel: .workshop)
                pocket(String(localized: "Ranch shop"), panel: .shop)
                pocket(String(localized: "Settings"), panel: .settings)
            }
        }
        .padding(13)
    }

    private func pocket(_ title: String, panel: RanchPanel, reward: Bool = false) -> some View {
        Button { open(panel) } label: {
            HStack(spacing: 7) {
                panel.menuIcon.view(size: 27)
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if reward {
                    Image(systemName: "sparkle")
                        .foregroundStyle(RanchTheme.honey)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 50)
            .ranchMenuCard(panel.menuAccent, highlighted: reward)
            .contentShape(.rect(cornerRadius: 15))
        }
        .buttonStyle(RanchMenuPress())
        .accessibilityValue(reward ? Text("Claim") : Text(verbatim: ""))
    }
}
