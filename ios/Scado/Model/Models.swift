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

    /// "Mozzarella" oppure "2× Mozzarella".
    var label: String { productLabel(name, quantity) }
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

    private init() {
        let s = Self.store
        defaultReminderDays = (s.array(forKey: "defaultReminderDays") as? [Int]).map(Set.init) ?? [3, 1, 0]
        notifyHour = s.object(forKey: "notifyHour") as? Int ?? 9
        notifyMinute = s.object(forKey: "notifyMinute") as? Int ?? 0
        themeMode = ThemeMode(rawValue: s.string(forKey: "themeMode") ?? "") ?? .system
    }
}
