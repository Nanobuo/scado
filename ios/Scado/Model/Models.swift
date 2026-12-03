import Foundation
import SwiftUI

struct Product: Identifiable, Equatable {
    var id: String
    var name: String
    /// Giorni dal 1/1/1970, come su Android.
    var expiryEpochDay: Int
    /// Quanti giorni prima della scadenza avvisare (0 = il giorno stesso).
    var reminderDays: [Int]
    var addedBy: String?
    var addedByName: String?
    /// Quante confezioni uguali, con la stessa scadenza.
    var quantity: Int = 1
    /// Giorno in cui è stato aperto, se aperto.
    var openedEpochDay: Int? = nil
    var barcode: String? = nil

    /// "Mozzarella" oppure "2× Mozzarella".
    var label: String { productLabel(name, quantity) }
    var isOpened: Bool { openedEpochDay != nil }
}

/// Una voce della lista della spesa condivisa.
struct ShoppingItem: Identifiable, Equatable {
    var id: String
    var name: String
    var quantity: Int
    var addedByName: String?
    var label: String { productLabel(name, quantity) }
}

/// Ciò che il frigo ricorda di un prodotto già inserito (suggerimenti, codici a barre).
struct CatalogItem: Identifiable, Equatable {
    var key: String
    var name: String
    /// Quanti giorni durava l'ultima volta (scadenza - giorno di inserimento).
    var lastDurationDays: Int?
    var count: Int
    var barcode: String?
    /// Quanti giorni dura una volta aperto, se l'abbiamo già aperto.
    var openedDays: Int?
    var id: String { key }
}

enum Outcome: String {
    case eaten, wasted
}

/// "Mangiato" o "buttato": serve per le statistiche.
struct ConsumptionEvent: Identifiable, Equatable {
    var id: String
    var name: String
    var quantity: Int
    var outcome: Outcome
    var epochDay: Int
}

/// Chiave del catalogo: il nome normalizzato, così "Latte " e "latte" coincidono.
/// Stessa regola dell'app Android.
func catalogKey(_ name: String) -> String {
    let lower = name.trimmed.lowercased()
    var out = ""
    var lastWasSeparator = false
    for ch in lower {
        if ch.isLetter || ch.isNumber {
            out.append(ch)
            lastWasSeparator = false
        } else if !lastWasSeparator {
            out.append("_")
            lastWasSeparator = true
        }
    }
    let trimmedOut = out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    let result = String(trimmedOut.prefix(80))
    return result.isEmpty ? "_" : result
}

extension Array where Element == CatalogItem {
    /// I prodotti del catalogo che corrispondono a ciò che si sta scrivendo.
    func matching(_ query: String, limit: Int = 4) -> [CatalogItem] {
        let q = query.trimmed.lowercased()
        guard !q.isEmpty else { return [] }
        return self
            .filter { $0.name.lowercased() != q && $0.name.lowercased().contains(q) }
            .sorted {
                let a = $0.name.lowercased().hasPrefix(q), b = $1.name.lowercased().hasPrefix(q)
                return a != b ? a : $0.count > $1.count
            }
            .prefix(limit)
            .map { $0 }
    }
}

func productLabel(_ name: String, _ quantity: Int) -> String {
    quantity > 1 ? "\(quantity)× \(name)" : name
}

let maxQuantity = 99
let suggestedReminders = [0, 1, 2, 3, 7]

/// Un "frigo": il database condiviso di un nucleo familiare.
struct Household: Equatable {
    var id: String
    var name: String
    var members: [String]
    var memberNames: [String: String]
    var inviteCode: String
}

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Sistema"
        case .light: return "Chiaro"
        case .dark: return "Scuro"
        }
    }
}

struct ScadoError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Preferenze di questo telefono.
@Observable
final class AppSettings {
    static let shared = AppSettings()
    private static let store = UserDefaults.standard

    var defaultReminderDays: Set<Int> {
        didSet { Self.store.set(Array(defaultReminderDays), forKey: "defaultReminderDays") }
    }
    var notifyHour: Int {
        didSet { Self.store.set(notifyHour, forKey: "notifyHour") }
    }
    var notifyMinute: Int {
        didSet { Self.store.set(notifyMinute, forKey: "notifyMinute") }
    }
    var themeMode: ThemeMode {
        didSet { Self.store.set(themeMode.rawValue, forKey: "themeMode") }
    }
    /// Una notifica al giorno con il riepilogo di cosa scade.
    var dailySummary: Bool {
        didSet { Self.store.set(dailySummary, forKey: "dailySummary") }
    }
    /// Quando finisce l'ultima confezione, il prodotto va nella lista della spesa.
    var autoAddToList: Bool {
        didSet { Self.store.set(autoAddToList, forKey: "autoAddToList") }
    }

    private init() {
        let s = Self.store
        defaultReminderDays = (s.array(forKey: "defaultReminderDays") as? [Int]).map(Set.init) ?? [3, 1, 0]
        notifyHour = s.object(forKey: "notifyHour") as? Int ?? 9
        notifyMinute = s.object(forKey: "notifyMinute") as? Int ?? 0
        themeMode = ThemeMode(rawValue: s.string(forKey: "themeMode") ?? "") ?? .system
        dailySummary = s.object(forKey: "dailySummary") as? Bool ?? false
        autoAddToList = s.object(forKey: "autoAddToList") as? Bool ?? true
    }
}
