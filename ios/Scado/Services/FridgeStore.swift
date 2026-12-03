import Foundation
import FirebaseFirestore

/// Tutto ciò che riguarda il frigo corrente.
@Observable
final class FridgeStore {
    let hid: String
    var me: Session.Me
    private(set) var products: [Product]?
    private(set) var household: Household?
    private(set) var shopping: [ShoppingItem]?
    private(set) var catalog: [CatalogItem] = []
    /// Mangiato/buttato degli ultimi sei mesi, per le statistiche.
    private(set) var events: [ConsumptionEvent]?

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
        listeners.append(FirebaseService.listenShopping(hid) { [weak self] items in
            self?.shopping = items
        })
        listeners.append(FirebaseService.listenCatalog(hid) { [weak self] items in
            self?.catalog = items
        })
        listeners.append(FirebaseService.listenEvents(hid, since: Dates.firstDayOfMonth(monthsAgo: 5)) { [weak self] events in
            self?.events = events
        })
    }

    deinit {
        listeners.forEach { $0.remove() }
    }

    func reschedule() {
        guard let products else { return }
        let s = AppSettings.shared
        ReminderScheduler.sync(hid: hid, products: products, hour: s.notifyHour, minute: s.notifyMinute,
                               dailySummary: s.dailySummary)
    }

    // MARK: - Prodotti

    func add(name: String, epochDay: Int, reminders: Set<Int>, quantity: Int, barcode: String? = nil) {
        FirebaseService.addProduct(hid: hid, name: name, epochDay: epochDay, reminders: reminders,
                                   quantity: quantity, uid: me.uid, userName: me.name, barcode: barcode)
        FirebaseService.rememberInCatalog(hid: hid, name: name, durationDays: epochDay - Dates.today, barcode: barcode)
        // Comprato: se era nella lista della spesa lo tolgo.
        if let item = shopping?.first(where: { catalogKey($0.name) == catalogKey(name) }) {
            FirebaseService.removeShoppingItem(hid: hid, id: item.id)
        }
    }

    func update(_ p: Product, name: String, epochDay: Int, reminders: Set<Int>, quantity: Int) {
        FirebaseService.updateProduct(hid: hid, id: p.id, name: name, epochDay: epochDay,
                                      reminders: reminders, quantity: quantity)
    }

    func delete(_ p: Product) { FirebaseService.deleteProduct(hid: hid, id: p.id) }

    func restore(_ p: Product) { FirebaseService.restoreProduct(hid: hid, p) }

    /// La scadenza da proporre per un prodotto già visto: quanto durava l'ultima volta.
    func suggestedDay(_ item: CatalogItem) -> Int? {
        guard let d = item.lastDurationDays, (0...3650).contains(d) else { return nil }
        return Dates.today + d
    }

    func catalogItem(named name: String) -> CatalogItem? {
        let key = catalogKey(name)
        return catalog.first { $0.key == key }
    }

    /// Dal codice a barre: prima quello che ricorda il frigo, poi Open Food Facts.
    func lookupBarcode(_ code: String) async -> (name: String?, day: Int?) {
        if let known = await FirebaseService.findByBarcode(hid: hid, barcode: code)
            ?? catalog.first(where: { $0.barcode == code }) {
            return (known.name, suggestedDay(known))
        }
        let name = await BarcodeLookup.productName(code)
        return (name, name.flatMap(catalogItem(named:)).flatMap(suggestedDay))
    }

    /// Mangiato o buttato: toglie una confezione e lo segna nelle statistiche.
    /// Ritorna l'azione che annulla tutto.
    func consume(_ p: Product, _ outcome: Outcome) -> () -> Void {
        let hid = hid
        let eventId = FirebaseService.recordEvent(hid: hid, name: p.name, quantity: 1, outcome: outcome,
                                                  epochDay: Dates.today, userName: me.name)
        var listItemId: String?
        if p.quantity > 1 {
            FirebaseService.setQuantity(hid: hid, id: p.id, quantity: p.quantity - 1)
        } else {
            FirebaseService.deleteProduct(hid: hid, id: p.id)
            let key = catalogKey(p.name)
            let listed = shopping?.contains { catalogKey($0.name) == key } ?? false
            let stillInFridge = products?.contains { $0.id != p.id && catalogKey($0.name) == key } ?? false
            if AppSettings.shared.autoAddToList && !listed && !stillInFridge {
                listItemId = FirebaseService.addShoppingItem(hid: hid, name: p.name, quantity: 1, userName: me.name)
            }
        }
        return {
            FirebaseService.deleteEvent(hid: hid, id: eventId)
            if let listItemId { FirebaseService.removeShoppingItem(hid: hid, id: listItemId) }
            if p.quantity > 1 {
                FirebaseService.setQuantity(hid: hid, id: p.id, quantity: p.quantity)
            } else {
                FirebaseService.restoreProduct(hid: hid, p)
            }
        }
    }

    /// "L'ho aperto": la scadenza diventa quella da aperto (se arriva prima).
    /// Con più confezioni se ne apre una sola, che diventa un prodotto a sé.
    func markOpened(_ p: Product, days: Int) {
        let today = Dates.today
        let newExpiry = min(p.expiryEpochDay, today + days)
        if p.quantity > 1 {
            FirebaseService.setQuantity(hid: hid, id: p.id, quantity: p.quantity - 1)
            let reminders = p.reminderDays.filter { $0 <= days }
            FirebaseService.addProduct(hid: hid, name: p.name, epochDay: newExpiry,
                                       reminders: Set(reminders.isEmpty ? [0] : reminders),
                                       quantity: 1, uid: me.uid, userName: me.name,
                                       barcode: p.barcode, openedEpochDay: today)
        } else {
            FirebaseService.markOpened(hid: hid, id: p.id, openedEpochDay: today, newExpiry: newExpiry)
        }
        FirebaseService.rememberOpenedDays(hid: hid, name: p.name, days: days)
    }

    func openedDays(for p: Product) -> Int? { catalogItem(named: p.name)?.openedDays }

    // MARK: - Lista della spesa

    func addToList(_ name: String, quantity: Int = 1) {
        let n = name.trimmed
        guard !n.isEmpty else { return }
        if let existing = shopping?.first(where: { catalogKey($0.name) == catalogKey(n) }) {
            FirebaseService.setShoppingQuantity(hid: hid, id: existing.id, quantity: existing.quantity + quantity)
        } else {
            FirebaseService.addShoppingItem(hid: hid, name: n, quantity: quantity, userName: me.name)
        }
    }

    func removeFromList(_ item: ShoppingItem) { FirebaseService.removeShoppingItem(hid: hid, id: item.id) }

    func restoreListItem(_ item: ShoppingItem) { FirebaseService.restoreShoppingItem(hid: hid, item) }

    func setListQuantity(_ item: ShoppingItem, _ quantity: Int) {
        FirebaseService.setShoppingQuantity(hid: hid, id: item.id, quantity: quantity)
    }

    // MARK: - Frigo e account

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
