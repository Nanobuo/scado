import Foundation
import FirebaseAuth
import FirebaseFirestore

/// Accesso a Firebase con la stessa struttura dati dell'app Android:
///
///  users/{uid}                       { displayName, householdId }
///  households/{hid}                  { name, members[], memberNames{}, inviteCode, ... }
///  households/{hid}/products/{pid}   i prodotti
///  households/{hid}/shopping/{id}    la lista della spesa
///  households/{hid}/catalog/{key}    prodotti già visti (suggerimenti, codici a barre)
///  households/{hid}/events/{id}      mangiato / buttato, per le statistiche
///  households/{hid}/joins/{uid}      prova che chi è entrato conosceva il codice
///  invites/{code}                    { householdId }
///
/// Le scritture sui prodotti non attendono il server: Firestore le salva
/// subito in locale e le sincronizza appena c'è rete.
enum FirebaseService {
    static var db: Firestore { Firestore.firestore() }
    private static func users() -> CollectionReference { db.collection("users") }
    private static func households() -> CollectionReference { db.collection("households") }
    private static func invites() -> CollectionReference { db.collection("invites") }
    private static func products(_ hid: String) -> CollectionReference {
        households().document(hid).collection("products")
    }
    private static func shopping(_ hid: String) -> CollectionReference {
        households().document(hid).collection("shopping")
    }
    private static func catalog(_ hid: String) -> CollectionReference {
        households().document(hid).collection("catalog")
    }
    private static func events(_ hid: String) -> CollectionReference {
        households().document(hid).collection("events")
    }

    // MARK: - Account

    static func signIn(email: String, password: String) async throws {
        _ = try await Auth.auth().signIn(withEmail: email.trimmed, password: password)
    }

    static func register(name: String, email: String, password: String) async throws {
        let result = try await Auth.auth().createUser(withEmail: email.trimmed, password: password)
        let change = result.user.createProfileChangeRequest()
        change.displayName = name.trimmed
        try await change.commitChanges()
        try await users().document(result.user.uid).setData(["displayName": name.trimmed], merge: true)
    }

    static func updateDisplayName(_ name: String) {
        guard let user = Auth.auth().currentUser else { return }
        let change = user.createProfileChangeRequest()
        change.displayName = name.trimmed
        change.commitChanges(completion: nil)
    }

    static func describe(_ error: Error) -> String {
        let e = error as NSError
        guard e.domain == AuthErrorDomain else { return error.localizedDescription }
        switch e.code {
        case 17026: return "Password troppo debole: usa almeno 6 caratteri."
        case 17007: return "Esiste già un account con questa email."
        case 17004, 17008, 17009, 17011: return "Email o password non corretti."
        case 17020: return "Nessuna connessione a internet."
        default: return error.localizedDescription
        }
    }

    // MARK: - Profilo e frigo

    static func listenUser(_ uid: String, _ onChange: @escaping (_ name: String?, _ householdId: String?) -> Void) -> ListenerRegistration {
        users().document(uid).addSnapshotListener { snap, _ in
            guard let snap else { return }
            onChange(snap.get("displayName") as? String, snap.get("householdId") as? String)
        }
    }

    static func listenHousehold(_ hid: String, _ onChange: @escaping (Household?) -> Void) -> ListenerRegistration {
        households().document(hid).addSnapshotListener { snap, _ in
            guard let snap else { return }
            guard snap.exists else { onChange(nil); return }
            onChange(Household(
                id: snap.documentID,
                name: snap.get("name") as? String ?? "Il nostro frigo",
                members: snap.get("members") as? [String] ?? [],
                memberNames: snap.get("memberNames") as? [String: String] ?? [:],
                inviteCode: snap.get("inviteCode") as? String ?? ""
            ))
        }
    }

    static func fetchHouseholdId(_ uid: String) async throws -> String? {
        try await users().document(uid).getDocument().get("householdId") as? String
    }

    static func createHousehold(uid: String, userName: String, name: String) async throws -> String {
        let ref = households().document()
        for _ in 0..<5 {
            let code = randomCode()
            let batch = db.batch()
            batch.setData([
                "name": name.trimmed,
                "members": [uid],
                "memberNames": [uid: userName],
                "inviteCode": code,
                "createdBy": uid,
                "createdAt": FieldValue.serverTimestamp(),
            ], forDocument: ref)
            batch.setData(["householdId": ref.documentID], forDocument: invites().document(code))
            batch.setData(["householdId": ref.documentID, "displayName": userName],
                          forDocument: users().document(uid), merge: true)
            do {
                try await batch.commit()
                return ref.documentID
            } catch let e as NSError where e.domain == FirestoreErrorDomain && e.code == 7 {
                // PERMISSION_DENIED: codice già usato da un altro frigo, ne provo un altro.
                continue
            }
        }
        throw ScadoError("Impossibile creare il frigo, riprova.")
    }

    static func joinHousehold(uid: String, userName: String, code rawCode: String) async throws {
        let code = rawCode.trimmed.uppercased()
        let invite = try await invites().document(code).getDocument()
        guard let hid = invite.get("householdId") as? String else {
            throw ScadoError("Codice non valido.")
        }
        let householdRef = households().document(hid)
        let batch = db.batch()
        batch.setData(["code": code, "at": FieldValue.serverTimestamp()],
                      forDocument: householdRef.collection("joins").document(uid))
        batch.updateData([
            "members": FieldValue.arrayUnion([uid]),
            "memberNames.\(uid)": userName,
        ], forDocument: householdRef)
        batch.setData(["householdId": hid, "displayName": userName],
                      forDocument: users().document(uid), merge: true)
        try await batch.commit()
    }

    static func leaveHousehold(uid: String, hid: String) async throws {
        let batch = db.batch()
        batch.updateData([
            "members": FieldValue.arrayRemove([uid]),
            "memberNames.\(uid)": FieldValue.delete(),
        ], forDocument: households().document(hid))
        batch.setData(["householdId": NSNull()], forDocument: users().document(uid), merge: true)
        try await batch.commit()
    }

    static func renameHousehold(_ hid: String, name: String) {
        households().document(hid).updateData(["name": name.trimmed])
    }

    static func renameUser(uid: String, hid: String, name: String) {
        let batch = db.batch()
        batch.setData(["displayName": name.trimmed], forDocument: users().document(uid), merge: true)
        batch.updateData(["memberNames.\(uid)": name.trimmed], forDocument: households().document(hid))
        batch.commit()
    }

    // MARK: - Prodotti

    static func listenProducts(_ hid: String, _ onChange: @escaping ([Product]) -> Void) -> ListenerRegistration {
        products(hid).order(by: "expiryEpochDay").addSnapshotListener { snap, _ in
            guard let snap else { return }
            onChange(snap.documents.compactMap(product(from:)))
        }
    }

    static func fetchProducts(_ hid: String) async throws -> [Product] {
        try await products(hid).getDocuments().documents.compactMap(product(from:))
    }

    static func addProduct(hid: String, name: String, epochDay: Int, reminders: Set<Int>,
                           quantity: Int, uid: String, userName: String,
                           barcode: String? = nil, openedEpochDay: Int? = nil) {
        var data: [String: Any] = [
            "name": name,
            "expiryEpochDay": epochDay,
            "reminderDays": reminders.sorted(),
            "quantity": quantity,
            "addedBy": uid,
            "addedByName": userName,
            "createdAt": FieldValue.serverTimestamp(),
        ]
        if let barcode { data["barcode"] = barcode }
        if let openedEpochDay { data["openedEpochDay"] = openedEpochDay }
        products(hid).document().setData(data)
    }

    /// Segna il prodotto come aperto: la nuova scadenza è quella "da aperto".
    static func markOpened(hid: String, id: String, openedEpochDay: Int, newExpiry: Int) {
        products(hid).document(id).updateData([
            "openedEpochDay": openedEpochDay,
            "expiryEpochDay": newExpiry,
        ])
    }

    static func updateProduct(hid: String, id: String, name: String, epochDay: Int,
                              reminders: Set<Int>, quantity: Int) {
        products(hid).document(id).updateData([
            "name": name,
            "expiryEpochDay": epochDay,
            "reminderDays": reminders.sorted(),
            "quantity": quantity,
        ])
    }

    static func setQuantity(hid: String, id: String, quantity: Int) {
        products(hid).document(id).updateData(["quantity": quantity])
    }

    static func deleteProduct(hid: String, id: String) {
        products(hid).document(id).delete()
    }

    static func restoreProduct(hid: String, _ p: Product) {
        var data: [String: Any] = [
            "name": p.name,
            "expiryEpochDay": p.expiryEpochDay,
            "reminderDays": p.reminderDays,
            "quantity": p.quantity,
            "createdAt": FieldValue.serverTimestamp(),
        ]
        if let addedBy = p.addedBy { data["addedBy"] = addedBy }
        if let addedByName = p.addedByName { data["addedByName"] = addedByName }
        if let barcode = p.barcode { data["barcode"] = barcode }
        if let opened = p.openedEpochDay { data["openedEpochDay"] = opened }
        products(hid).document(p.id).setData(data)
    }

    private static func product(from doc: DocumentSnapshot) -> Product? {
        guard let name = doc.get("name") as? String,
              let expiry = (doc.get("expiryEpochDay") as? NSNumber)?.intValue else { return nil }
        let reminders = (doc.get("reminderDays") as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
        // I prodotti salvati prima che esistesse la quantità valgono 1.
        let quantity = min(max((doc.get("quantity") as? NSNumber)?.intValue ?? 1, 1), maxQuantity)
        return Product(
            id: doc.documentID,
            name: name,
            expiryEpochDay: expiry,
            reminderDays: reminders,
            addedBy: doc.get("addedBy") as? String,
            addedByName: doc.get("addedByName") as? String,
            quantity: quantity,
            openedEpochDay: (doc.get("openedEpochDay") as? NSNumber)?.intValue,
            barcode: doc.get("barcode") as? String
        )
    }

    // MARK: - Lista della spesa

    static func listenShopping(_ hid: String, _ onChange: @escaping ([ShoppingItem]) -> Void) -> ListenerRegistration {
        shopping(hid).order(by: "createdAt").addSnapshotListener { snap, _ in
            guard let snap else { return }
            onChange(snap.documents.compactMap { d in
                guard let name = d.get("name") as? String else { return nil }
                let q = min(max((d.get("quantity") as? NSNumber)?.intValue ?? 1, 1), maxQuantity)
                return ShoppingItem(id: d.documentID, name: name, quantity: q,
                                    addedByName: d.get("addedByName") as? String)
            })
        }
    }

    /// Ritorna l'id della nuova voce (per poterla annullare).
    @discardableResult
    static func addShoppingItem(hid: String, name: String, quantity: Int, userName: String) -> String {
        let doc = shopping(hid).document()
        doc.setData([
            "name": name.trimmed,
            "quantity": min(max(quantity, 1), maxQuantity),
            "addedByName": userName,
            "createdAt": FieldValue.serverTimestamp(),
        ])
        return doc.documentID
    }

    static func setShoppingQuantity(hid: String, id: String, quantity: Int) {
        shopping(hid).document(id).updateData(["quantity": min(max(quantity, 1), maxQuantity)])
    }

    static func removeShoppingItem(hid: String, id: String) {
        shopping(hid).document(id).delete()
    }

    static func restoreShoppingItem(hid: String, _ item: ShoppingItem) {
        var data: [String: Any] = [
            "name": item.name,
            "quantity": item.quantity,
            "createdAt": FieldValue.serverTimestamp(),
        ]
        if let by = item.addedByName { data["addedByName"] = by }
        shopping(hid).document(item.id).setData(data)
    }

    // MARK: - Catalogo

    static func listenCatalog(_ hid: String, _ onChange: @escaping ([CatalogItem]) -> Void) -> ListenerRegistration {
        catalog(hid).addSnapshotListener { snap, _ in
            guard let snap else { return }
            onChange(snap.documents.compactMap(catalogItem(from:)).sorted { $0.count > $1.count })
        }
    }

    static func rememberInCatalog(hid: String, name: String, durationDays: Int, barcode: String?) {
        var data: [String: Any] = [
            "name": name.trimmed,
            "lastDurationDays": durationDays,
            "count": FieldValue.increment(Int64(1)),
            "updatedAt": FieldValue.serverTimestamp(),
        ]
        if let barcode { data["barcode"] = barcode }
        catalog(hid).document(catalogKey(name)).setData(data, merge: true)
    }

    static func rememberOpenedDays(hid: String, name: String, days: Int) {
        catalog(hid).document(catalogKey(name)).setData(["name": name.trimmed, "openedDays": days], merge: true)
    }

    static func findByBarcode(hid: String, barcode: String) async -> CatalogItem? {
        let snap = try? await catalog(hid).whereField("barcode", isEqualTo: barcode).limit(to: 1).getDocuments()
        return snap?.documents.first.flatMap(catalogItem(from:))
    }

    private static func catalogItem(from d: DocumentSnapshot) -> CatalogItem? {
        guard let name = d.get("name") as? String else { return nil }
        return CatalogItem(
            key: d.documentID,
            name: name,
            lastDurationDays: (d.get("lastDurationDays") as? NSNumber)?.intValue,
            count: (d.get("count") as? NSNumber)?.intValue ?? 0,
            barcode: d.get("barcode") as? String,
            openedDays: (d.get("openedDays") as? NSNumber)?.intValue
        )
    }

    // MARK: - Mangiato o buttato

    static func listenEvents(_ hid: String, since epochDay: Int, _ onChange: @escaping ([ConsumptionEvent]) -> Void) -> ListenerRegistration {
        events(hid).whereField("epochDay", isGreaterThanOrEqualTo: epochDay).addSnapshotListener { snap, _ in
            guard let snap else { return }
            onChange(snap.documents.compactMap { d in
                guard let name = d.get("name") as? String,
                      let outcome = Outcome(rawValue: d.get("outcome") as? String ?? ""),
                      let day = (d.get("epochDay") as? NSNumber)?.intValue else { return nil }
                return ConsumptionEvent(id: d.documentID, name: name,
                                        quantity: (d.get("quantity") as? NSNumber)?.intValue ?? 1,
                                        outcome: outcome, epochDay: day)
            })
        }
    }

    /// Ritorna l'id dell'evento, per poterlo annullare.
    static func recordEvent(hid: String, name: String, quantity: Int, outcome: Outcome,
                            epochDay: Int, userName: String) -> String {
        let doc = events(hid).document()
        doc.setData([
            "name": name,
            "quantity": quantity,
            "outcome": outcome.rawValue,
            "epochDay": epochDay,
            "byName": userName,
            "at": FieldValue.serverTimestamp(),
        ])
        return doc.documentID
    }

    static func deleteEvent(hid: String, id: String) {
        events(hid).document(id).delete()
    }

    private static func randomCode() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<6).map { _ in alphabet.randomElement()! })
    }
}
