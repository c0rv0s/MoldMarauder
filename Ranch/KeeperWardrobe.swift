import SwiftUI

struct KeeperWardrobe: View {
    let library: RanchLibrary
    let store: RanchStore
    private let editing: KeeperAppearance?
    private let onSelect: ((KeeperOutfit?) -> Void)?

    private static let looks: [KeeperOutfit?] = KeeperOutfit.allCases + [nil]
    // Duplicate endpoints allow a continuous swipe from the last look back to the first.
    private static let pages = Array(looks.suffix(1)) + looks + Array(looks.prefix(1))

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page: Int
    @State private var turn = 0
    @State private var notice: String?

    init(library: RanchLibrary, store: RanchStore, startingAt outfit: KeeperOutfit? = nil,
         editing: KeeperAppearance? = nil, onSelect: ((KeeperOutfit?) -> Void)? = nil) {
        self.library = library
        self.store = store
        self.editing = editing
        self.onSelect = onSelect
        let initial = outfit ?? library.game.keeperLook.outfit ?? .santa
        _page = State(initialValue: 1 + (Self.looks.firstIndex(of: initial) ?? 0))
    }

    private var base: KeeperAppearance { editing ?? library.game.keeperLook }
    private var outfit: KeeperOutfit? { Self.pages[page] }
    private var position: Int { (page + Self.looks.count - 1) % Self.looks.count + 1 }
    private var accent: Color { outfit.map { Color(pigment($0.colors.accent)) } ?? RanchTheme.mint }
    private var busy: Bool { store.purchasingProductID != nil || store.isRestoring }

    private func appearance(for outfit: KeeperOutfit?) -> KeeperAppearance {
        var look = base
        look.outfit = outfit
        return look
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Keeper wardrobe").font(RanchTheme.title(24)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: {
                    RanchIcon.close.view(size: 22).frame(width: 44, height: 44).contentShape(.rect)
                }
                .accessibilityLabel(Text("Close"))
            }
            GeometryReader { proxy in
                if verticalSize == .compact || proxy.size.width > proxy.size.height {
                    HStack(spacing: 20) {
                        carousel
                        ScrollView { controls }.frame(width: min(380, proxy.size.width * 0.45))
                    }
                } else {
                    VStack(spacing: 12) {
                        carousel
                        if typeSize.isAccessibilitySize {
                            ScrollView { controls }.frame(height: proxy.size.height * 0.52)
                        } else {
                            controls.fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 10)
        .frame(maxWidth: 850).frame(maxWidth: .infinity)
        .foregroundStyle(RanchTheme.cream)
        .background { RanchMenuBackdrop(accent: accent) }
        .buttonStyle(.plain)
        .preferredColorScheme(.dark)
        .task { await store.load() }
    }

    private var carousel: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView(selection: $page) {
                ForEach(Self.pages.indices, id: \.self) { index in
                    let item = Self.pages[index]
                    let tint = item.map { Color(pigment($0.colors.accent)) } ?? RanchTheme.mint
                    ZStack {
                        LinearGradient(colors: [tint.opacity(0.48), RanchTheme.raised, RanchTheme.base],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        if abs(index - page) <= 1 {
                            KeeperPortrait(look: appearance(for: item), turn: page == index ? turn : 0, active: page == index)
                                .allowsHitTesting(false)
                        }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .accessibilityHidden(true)
            .disabled(busy)
            .onChange(of: page) { _, index in
                turn = 0
                notice = nil
                guard index == 0 || index == Self.pages.count - 1 else { return }
                var instant = Transaction(animation: nil)
                instant.disablesAnimations = true
                withTransaction(instant) { page = index == 0 ? Self.looks.count : 1 }
            }
            Button { turn += 1 } label: {
                RanchIcon.turn.view(size: 23).frame(width: 44, height: 44)
                    .background(RanchTheme.base.opacity(0.80), in: .circle)
            }
            .accessibilityLabel(Text("Turn keeper")).padding(10)
        }
        .clipShape(.rect(cornerRadius: 24))
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard !busy else { return }
        let next: Int
        switch direction {
        case .increment: next = (page % Self.looks.count) + 1
        case .decrement: next = (page + Self.looks.count - 2) % Self.looks.count + 1
        @unknown default: return
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { page = next }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            VStack(spacing: 4) {
                Text(verbatim: "\(position) / \(Self.looks.count)")
                    .font(.caption.monospacedDigit()).foregroundStyle(RanchTheme.muted)
                    .accessibilityHidden(true)
                Text(outfit?.name ?? String(localized: "Classic keeper"))
                    .font(RanchTheme.title(22)).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityAdjustableAction(step)
                    .accessibilityIdentifier("wardrobeName")
            }
            if let outfit {
                Text(outfit.detail)
                    .font(RanchTheme.body(14)).foregroundStyle(RanchTheme.muted)
                    .multilineTextAlignment(.center)
            }
            action
            if let notice { Text(notice).font(RanchTheme.body(14)).multilineTextAlignment(.center) }
            Button {
                Task { notice = await store.restore(in: library) }
            } label: {
                Text("Restore purchases").font(RanchTheme.body(14)).frame(minHeight: 44).contentShape(.rect)
            }
        }
        .disabled(busy)
        .simultaneousGesture(DragGesture(minimumDistance: 35).onEnded { drag in
            let offset = drag.translation
            guard abs(offset.width) > abs(offset.height) * 1.5 else { return }
            step(offset.width < 0 ? .increment : .decrement)
        })
    }

    @ViewBuilder private var action: some View {
        if base.outfit == outfit {
            Label("Equipped", systemImage: "checkmark").font(RanchTheme.body(17, weight: .bold))
                .foregroundStyle(accent).frame(minHeight: 44)
        } else if let outfit, !library.game.ownedOutfits.contains(outfit) {
            if let product = store.outfitProducts[outfit.productID] {
                Button {
                    notice = nil
                    Task { notice = await store.buy(outfit, in: library) }
                } label: {
                    if store.purchasingProductID == product.id { ProgressView() }
                    else { Text("Unlock for \(product.displayPrice)") }
                }
                .buttonStyle(RanchActionStyle(color: accent))
            } else if store.isLoading {
                ProgressView().frame(minHeight: 44)
            } else {
                Button("Price unavailable · Try again") { Task { await store.load() } }
                    .buttonStyle(RanchActionStyle())
            }
        } else {
            Button(outfit?.isCharacter == true ? String(localized: "Play as this character") : String(localized: "Equip outfit")) {
                if let onSelect {
                    onSelect(outfit)
                    dismiss()
                } else {
                    library.game.saveKeeper(appearance(for: outfit))
                }
                notice = nil
                RanchSound.shared.play(.confirm)
            }
            .buttonStyle(RanchActionStyle(color: accent))
        }
    }
}
