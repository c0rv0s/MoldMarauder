import Foundation
import Observation

struct RanchSlot: Codable, Identifiable, Equatable {
    let id: String
    var name: String
}

@MainActor @Observable
final class RanchLibrary {
    private struct Index: Codable {
        var slots: [RanchSlot]
        var selected: String
    }

    private static let indexKey = "ranch.saveLibrary.v2"
    private static let retiredPurchasesKey = "ranch.retiredSporePurchases"
    private let defaults: UserDefaults
    private(set) var game: RanchGame
    private(set) var slots: [RanchSlot]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Self.indexKey) == nil {
            let old = "ranch.saveLibrary.v1"
            if let data = defaults.data(forKey:old), let index = try? JSONDecoder().decode(Index.self,from:data) {
                for slot in index.slots where slot.id.hasPrefix("ranch.save.") { defaults.removeObject(forKey:slot.id) }
            }
            defaults.removeObject(forKey:old)
            defaults.removeObject(forKey:"ranch.v1")
        }
        let main = RanchSlot(id: RanchGame.originalSaveKey, name: String(localized: "Main ranch"))
        let index = defaults.data(forKey: Self.indexKey).flatMap { try? JSONDecoder().decode(Index.self, from: $0) }
        var files = index?.slots ?? [main]
        let selected = files.first { $0.id == index?.selected } ?? files.first ?? main
        let candidates = [selected] + files.filter { $0.id != selected.id }
        if let (slot, state) = candidates.lazy.compactMap({ slot in
            Self.read(slot, from: defaults).map { (slot, $0) }
        }).first {
            game = RanchGame(defaults: defaults, saveKey: slot.id, initialState: state)
        } else {
            let fresh = index == nil && defaults.object(forKey: main.id) == nil
                ? main : RanchSlot(id: Self.newID(), name: String(localized: "New ranch"))
            if !files.contains(fresh) { files.append(fresh) }
            game = RanchGame(defaults: defaults, saveKey: fresh.id, initialState: RanchSave())
        }
        slots = files
        storeIndex()
    }

    private static func newID() -> String { "ranch.save." + UUID().uuidString }

    private static func read(_ slot: RanchSlot, from defaults: UserDefaults) -> RanchSave? {
        defaults.data(forKey: slot.id).flatMap(RanchSave.load(from:))
    }

    func snapshot(of slot: RanchSlot) -> RanchSave? {
        slot.id == game.saveKey ? game.state : Self.read(slot, from: defaults)
    }

    @discardableResult
    func open(_ slot: RanchSlot) -> Bool {
        guard slots.contains(where: { $0.id == slot.id }), let state = snapshot(of: slot) else { return false }
        if slot.id != game.saveKey { activate(slot, state: state) }
        return true
    }

    func newGame() {
        add(name: String(localized: "New ranch"), state: RanchSave())
    }

    @discardableResult
    func duplicate(_ slot: RanchSlot) -> Bool {
        guard slots.contains(where: { $0.id == slot.id }), var state = snapshot(of: slot) else { return false }
        state.purchaseToken = nil
        state.sporePurchases = nil
        add(name: String(localized: "\(slot.name) copy"), state: state)
        return true
    }

    func creditPurchase(_ transaction: UInt64, reward: RanchPurchase, token: UUID?) -> Bool {
        if retiredPurchases.contains(String(transaction)) { return true }
        if game.state.sporePurchases?.contains(transaction) == true { return true }

        var destination: (RanchSlot, RanchSave)?
        for slot in slots where slot.id != game.saveKey {
            guard let saved = Self.read(slot, from: defaults) else { continue }
            if saved.sporePurchases?.contains(transaction) == true { return true }
            if let token, saved.purchaseToken == token { destination = (slot, saved) }
        }
        if let (slot, saved) = destination {
            var updated = saved
            guard updated.addPurchase(transaction, reward: reward),
                  let data = try? JSONEncoder().encode(updated) else { return false }
            defaults.set(data, forKey: slot.id)
            return true
        }
        return game.creditPurchase(transaction, reward: reward)
    }

    private var retiredPurchases: Set<String> {
        Set(defaults.stringArray(forKey: Self.retiredPurchasesKey) ?? [])
    }

    private func add(name: String, state: RanchSave) {
        var candidate = name
        var number = 2
        while slots.contains(where: { $0.name == candidate }) {
            candidate = String(localized: "\(name) \(number)")
            number += 1
        }
        let slot = RanchSlot(id: Self.newID(), name: candidate)
        slots.append(slot)
        activate(slot, state: state)
    }

    private func activate(_ slot: RanchSlot, state: RanchSave) {
        let ownedOutfits = game.ownedOutfits
        game.endSession()
        game = RanchGame(defaults: defaults, saveKey: slot.id, initialState: state)
        game.ownedOutfits = ownedOutfits
        storeIndex()
    }

    func rename(_ slot: RanchSlot, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let i = slots.firstIndex(where: { $0.id == slot.id }) else { return }
        slots[i].name = clean
        storeIndex()
    }

    func delete(_ slot: RanchSlot) {
        guard slot.id != game.saveKey, slots.contains(where: { $0.id == slot.id }) else { return }
        if let purchases = Self.read(slot, from: defaults)?.sporePurchases, !purchases.isEmpty {
            let receipts = retiredPurchases.union(purchases.map(String.init))
            defaults.set(Array(receipts), forKey: Self.retiredPurchasesKey)
        }
        slots.removeAll { $0.id == slot.id }
        storeIndex()
        defaults.removeObject(forKey: slot.id)
    }

    private func storeIndex() {
        let index = Index(slots: slots, selected: game.saveKey)
        if let data = try? JSONEncoder().encode(index) { defaults.set(data, forKey: Self.indexKey) }
    }
}
