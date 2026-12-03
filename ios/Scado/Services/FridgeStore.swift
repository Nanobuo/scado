import Foundation
import FirebaseFirestore

/// Tutto ciò che riguarda il frigo corrente.
@Observable
final class FridgeStore {
    let hid: String
    var me: Session.Me
    private(set) var products: [Product]?
    private(set) var household: Household?

    @ObservationIgnored private var listeners: [ListenerRegistration] = []

    init(me: Session.Me, hid: String) {
        self.me = me
        self.hid = hid
        listeners.append(FirebaseService.listenProducts(hid) { [weak self] products in
            self?.products = products
            // Ogni cambiamento (anche dall'altro telefono) riprogramma le notifiche.
            self?.reschedule()
        })
        listeners.append(FirebaseService.listenHousehold(hid) { [weak self] household in
            self?.household = household
        })
    }

    deinit {
        listeners.forEach { $0.remove() }
    }

    func reschedule() {
        guard let products else { return }
        let s = AppSettings.shared
        ReminderScheduler.sync(hid: hid, products: products, hour: s.notifyHour, minute: s.notifyMinute)
    }

    func add(name: String, epochDay: Int, reminders: Set<Int>, quantity: Int) {
        FirebaseService.addProduct(hid: hid, name: name, epochDay: epochDay, reminders: reminders,
                                   quantity: quantity, uid: me.uid, userName: me.name)
    }

    func update(_ p: Product, name: String, epochDay: Int, reminders: Set<Int>, quantity: Int) {
        FirebaseService.updateProduct(hid: hid, id: p.id, name: name, epochDay: epochDay,
                                      reminders: reminders, quantity: quantity)
    }

    func setQuantity(_ p: Product, _ quantity: Int) {
        FirebaseService.setQuantity(hid: hid, id: p.id, quantity: quantity)
    }

    func delete(_ p: Product) { FirebaseService.deleteProduct(hid: hid, id: p.id) }

    func restore(_ p: Product) { FirebaseService.restoreProduct(hid: hid, p) }

    func renameFridge(_ name: String) {
        guard !name.trimmed.isEmpty else { return }
        FirebaseService.renameHousehold(hid, name: name)
    }

    func renameMe(_ name: String) {
        guard !name.trimmed.isEmpty else { return }
        me.name = name.trimmed
        FirebaseService.renameUser(uid: me.uid, hid: hid, name: name)
        FirebaseService.updateDisplayName(name)
    }

    func leave() async throws {
        try await FirebaseService.leaveHousehold(uid: me.uid, hid: hid)
        ReminderScheduler.cancelAll()
    }
}
