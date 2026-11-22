import StoreKit
import SwiftUI

@MainActor @Observable
final class RanchStore {
    private static let diamondPacks = [10, 30, 100, 250]
    private static let productPrefix = "com.SpaceyDreams.MoldMarauder.Ranch."

    struct Pack: Identifiable {
        let product: Product
        let diamonds: Int
        var id: String { product.id }
    }

    private(set) var offers: [Pack] = []
    private(set) var outfitProducts: [String: Product] = [:]
    private var ownershipRevision = 0
    private(set) var isRestoring = false
    private(set) var isLoading = false
    private(set) var purchasingProductID: String?

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let ids = Self.diamondPacks.map { Self.productPrefix + "diamonds." + String($0) }
            let products = try await Product.products(for: ids + KeeperOutfit.allCases.map(\.productID))
            outfitProducts = Dictionary(uniqueKeysWithValues: products.filter { $0.type == .nonConsumable }.map { ($0.id, $0) })
            offers = products.compactMap { product in
                guard product.type == .consumable, case .diamonds(let amount) = Self.reward(for: product.id, quantity: 1) else { return nil }
                return Pack(product: product, diamonds: amount)
            }.sorted { $0.diamonds < $1.diamonds }
        } catch {
            offers = []
            outfitProducts = [:]
        }
    }

    func buy(_ pack: Pack, in library: RanchLibrary) async -> String? {
        guard let token = library.game.purchaseToken() else {
            return String(localized: "Your ranch could not be saved. Try again.")
        }
        return await purchase(pack.product, in: library, options: [.appAccountToken(token)],
                              success: String(localized: "\(pack.diamonds) diamonds added to your ranch."),
                              pending: String(localized: "Diamond delivery is pending. Reopen the game to retry."))
    }

    func buy(_ outfit: KeeperOutfit, in library: RanchLibrary) async -> String? {
        guard !library.game.ownedOutfits.contains(outfit), let product = outfitProducts[outfit.productID] else { return nil }
        return await purchase(product, in: library, options: [], success: nil,
                              pending: String(localized: "Outfit unlock pending. Try restoring purchases."))
    }

    private func purchase(_ product: Product, in library: RanchLibrary, options: Set<Product.PurchaseOption>,
                          success: String?, pending: String) async -> String? {
        guard purchasingProductID == nil, !isRestoring else { return nil }
        guard AppStore.canMakePayments else { return String(localized: "Purchases are disabled on this device.") }
        purchasingProductID = product.id
        defer { purchasingProductID = nil }
        do {
            switch try await product.purchase(options: options) {
            case .success(let result):
                if await deliver(result, to: library) {
                    return success
                }
                return pending
            case .pending:
                return String(localized: "Purchase pending approval.")
            case .userCancelled:
                return nil
            @unknown default:
                return String(localized: "Purchase status is unavailable.")
            }
        } catch {
            return String(localized: "The purchase couldn’t be completed. Try again.")
        }
    }

    func listen(in library: RanchLibrary) async {
        async let recovery: Void = recoverUnfinished(in: library)
        async let ownership: Void = refreshOwnership(in: library)
        for await result in StoreKit.Transaction.updates {
            _ = await deliver(result, to: library)
        }
        _ = await (recovery, ownership)
    }

    func refreshOwnership(in library: RanchLibrary) async {
        ownershipRevision += 1
        let revision = ownershipRevision
        var owned: Set<KeeperOutfit> = []
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil,
                  transaction.productType == .nonConsumable,
                  let outfit = KeeperOutfit.allCases.first(where: { $0.productID == transaction.productID })
            else { continue }
            owned.insert(outfit)
        }
        if !Task.isCancelled, revision == ownershipRevision { library.game.ownedOutfits = owned }
    }

    func restore(in library: RanchLibrary) async -> String? {
        guard !isRestoring, purchasingProductID == nil else { return nil }
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            await refreshOwnership(in: library)
            return library.game.ownedOutfits.isEmpty ? String(localized: "No outfit purchases found.") : String(localized: "Outfit purchases restored.")
        } catch {
            return String(localized: "Couldn’t restore purchases. Try again.")
        }
    }

    private func recoverUnfinished(in library: RanchLibrary) async {
        for await result in StoreKit.Transaction.unfinished {
            _ = await deliver(result, to: library)
        }
    }

    private func deliver(_ result: VerificationResult<StoreKit.Transaction>, to library: RanchLibrary) async -> Bool {
        guard case .verified(let transaction) = result else { return false }
        if transaction.productType == .nonConsumable,
           let outfit = KeeperOutfit.allCases.first(where: { $0.productID == transaction.productID }) {
            if transaction.revocationDate == nil {
                library.game.ownedOutfits.insert(outfit)
            } else {
                library.game.ownedOutfits.remove(outfit)
            }
            await refreshOwnership(in: library)
            await transaction.finish()
            return transaction.revocationDate == nil
        }
        guard transaction.productType == .consumable,
              let reward = Self.reward(for: transaction.productID, quantity: transaction.purchasedQuantity),
              library.creditPurchase(transaction.id, reward: reward, token: transaction.appAccountToken)
        else { return false }
        await transaction.finish()
        return true
    }

    private static func reward(for productID: String, quantity: Int) -> RanchPurchase? {
        guard quantity > 0 else { return nil }
        if let diamonds = diamondPacks.first(where: { productPrefix + "diamonds." + String($0) == productID }) {
            let (amount, overflow) = diamonds.multipliedReportingOverflow(by: quantity)
            return overflow ? nil : .diamonds(amount)
        }
        // Fulfill spore purchases started in older builds.
        if let spores = [500, 1_500, 5_000].first(where: { productPrefix + "spores." + String($0) == productID }) {
            let (amount, overflow) = spores.multipliedReportingOverflow(by: quantity)
            return overflow ? nil : .spores(amount)
        }
        return nil
    }
}

struct RanchShop: View {
    let library: RanchLibrary
    let store: RanchStore
    @State private var notice: String?
    @State private var showingWardrobe = false
    private var game: RanchGame { library.game }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            let walletLayout = ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { balances }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) { balances }
            }
            walletLayout
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                .foregroundStyle(RanchTheme.honey)
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ranchMenuCard(RanchPanel.shop.menuAccent, highlighted: true)
                .accessibilityElement(children: .combine)
            Button { showingWardrobe = true } label: {
                HStack {
                    RanchIcon.keeper.label(String(localized: "Keeper wardrobe"), size: 28)
                    Spacer()
                    RanchIcon.next.view(size: 20)
                }
                .font(RanchTheme.body(17, weight: .bold))
                .padding(14)
                .ranchMenuCard(RanchTheme.pink, highlighted: true)
            }
            .buttonStyle(.plain)
            offlineEarnings
            diamondOffers
            sporeExchange
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fullScreenCover(isPresented: $showingWardrobe) {
            KeeperWardrobe(library: library, store: store)
        }
        .task { await store.load() }
    }

    @ViewBuilder private var balances: some View {
        RanchIcon.diamond.label(String(localized: "\(game.state.diamonds) diamonds"))
        RanchIcon.spores.label(String(localized: "\(amount(game.state.spores)) spores"))
    }

    private var offlineEarnings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Offline earnings")
                .font(.system(.headline, design: .serif, weight: .heavy))
                .foregroundStyle(RanchTheme.mint)
                .accessibilityAddTraits(.isHeader)
            Text("While away, you earn spores at \(game.offlineHarvest.rate.formatted(.percent)) of the normal rate for up to \(OfflineHarvest.durationLabel).")
                .font(RanchTheme.body(15))
            if let offer = game.offlineHarvest.nextUpgrade {
                Button {
                    if game.buyOfflineUpgrade(to: offer.tier) { RanchSound.shared.play(.confirm) }
                } label: {
                    Text("Permanently raise to \(offer.tier.rate.formatted(.percent)) for \(offer.diamonds) diamonds")
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(RanchActionStyle(color: RanchTheme.mint))
                .disabled(game.state.diamonds < offer.diamonds)
            } else {
                Text("Maxed").font(RanchTheme.body(13)).foregroundStyle(RanchTheme.muted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ranchMenuCard(RanchTheme.mint)
    }

    private var diamondOffers: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Buy diamonds")
                .font(.system(.headline, design: .serif, weight: .heavy))
                .foregroundStyle(RanchPanel.shop.menuAccent)
                .accessibilityAddTraits(.isHeader)
            if store.offers.isEmpty {
                if store.isLoading {
                    ProgressView("Loading diamond packs…")
                } else {
                    Text("Diamond packs are currently unavailable.")
                        .foregroundStyle(RanchTheme.muted)
                    Button("Try again") { Task { await store.load() } }
                        .buttonStyle(RanchActionStyle())
                }
            }
            ForEach(store.offers) { pack in
                let purchasing = store.purchasingProductID == pack.id
                HStack(spacing: 14) {
                    RanchIcon.diamond.label(String(localized: "\(pack.diamonds) diamonds"), size: 22)
                        .font(RanchTheme.body(17, weight: .bold))
                    Spacer(minLength: 4)
                    Button {
                        notice = nil
                        Task { notice = await store.buy(pack, in: library) }
                    } label: {
                        Text(verbatim: pack.product.displayPrice)
                            .opacity(purchasing ? 0 : 1)
                            .overlay {
                                if purchasing {
                                    ProgressView().controlSize(.small).tint(RanchTheme.honey)
                                        .accessibilityHidden(true)
                                }
                            }
                    }
                    .buttonStyle(RanchActionStyle())
                    .accessibilityLabel("Buy \(pack.diamonds) diamonds for \(pack.product.displayPrice)")
                    .accessibilityValue(purchasing ? Text("Completing purchase…") : Text(verbatim: ""))
                    .disabled(store.purchasingProductID != nil)
                }
                .padding(14)
                .ranchMenuCard(RanchPanel.shop.menuAccent)
            }
            if let notice {
                Text(notice).foregroundStyle(RanchTheme.muted)
            }
        }
    }

    private var sporeExchange: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Trade diamonds for spores")
                .font(.system(.headline, design: .serif, weight: .heavy))
                .foregroundStyle(RanchTheme.mint)
                .accessibilityAddTraits(.isHeader)
            ForEach(SporeExchange.allCases) { offer in
                HStack(spacing: 14) {
                    RanchIcon.spores.label(String(localized: "\(offer.spores) spores"), size: 22)
                        .font(RanchTheme.body(17, weight: .bold))
                    Spacer(minLength: 4)
                    Button {
                        if game.exchangeDiamonds(for: offer) { RanchSound.shared.play(.confirm) }
                    } label: {
                        RanchIcon.diamond.label(offer.diamonds.formatted())
                    }
                    .buttonStyle(RanchActionStyle(color: RanchTheme.mint))
                    .accessibilityLabel("Trade \(offer.diamonds) diamonds for \(offer.spores) spores")
                    .disabled(game.state.diamonds < offer.diamonds)
                }
                .padding(14)
                .ranchMenuCard(RanchTheme.mint)
            }
        }
    }
}
