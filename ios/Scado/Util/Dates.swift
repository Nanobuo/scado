import Foundation

/// Le date di scadenza sono salvate come "giorni dal 1/1/1970" (come su Android),
/// così non dipendono dal fuso orario.
enum Dates {
    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static var local: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        c.locale = Locale(identifier: "it_IT")
        return c
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "EEE d MMM yyyy"
        return f
    }()

    static func epochDay(of date: Date) -> Int {
        let comps = local.dateComponents([.year, .month, .day], from: date)
        let utcDate = utc.date(from: comps) ?? date
        return Int((utcDate.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// Anno, mese e giorno corrispondenti al giorno indicato.
    static func components(epochDay: Int) -> DateComponents {
        let utcDate = Date(timeIntervalSince1970: Double(epochDay) * 86_400)
        return utc.dateComponents([.year, .month, .day], from: utcDate)
    }

    /// Mezzanotte locale del giorno indicato.
    static func date(fromEpochDay epochDay: Int) -> Date {
        local.date(from: components(epochDay: epochDay)) ?? Date()
    }

    static var today: Int { epochDay(of: Date()) }

    static func daysLeft(_ epochDay: Int) -> Int { epochDay - today }

    static func plus(days: Int = 0, weeks: Int = 0, months: Int = 0) -> Int {
        var d = Date()
        d = local.date(byAdding: .day, value: days + weeks * 7, to: d) ?? d
        d = local.date(byAdding: .month, value: months, to: d) ?? d
        return epochDay(of: d)
    }

    static func format(_ epochDay: Int) -> String {
        formatter.string(from: date(fromEpochDay: epochDay)).capitalizedFirst
    }

    static func relative(_ epochDay: Int) -> String {
        let d = daysLeft(epochDay)
        switch d {
        case ..<(-1): return "Scaduto da \(-d) giorni"
        case -1: return "Scaduto ieri"
        case 0: return "Scade oggi"
        case 1: return "Scade domani"
        default: return "Scade tra \(d) giorni"
        }
    }

    static func shortRelative(_ epochDay: Int) -> String {
        let d = daysLeft(epochDay)
        switch d {
        case ..<0: return "scaduto"
        case 0: return "oggi"
        case 1: return "domani"
        default: return "\(d) gg"
        }
    }

    /// Primo giorno del mese, N mesi fa.
    static func firstDayOfMonth(monthsAgo: Int) -> Int {
        let start = local.date(from: local.dateComponents([.year, .month], from: Date())) ?? Date()
        let d = local.date(byAdding: .month, value: -monthsAgo, to: start) ?? start
        return epochDay(of: d)
    }

    /// "2 giorni", "1 settimana", "1 mese"...
    static func relativeDays(_ days: Int) -> String {
        switch days {
        case 1: return "1 giorno"
        case 7: return "1 settimana"
        case 14: return "2 settimane"
        case 30: return "1 mese"
        default: return "\(days) giorni"
        }
    }

    static func reminderLabel(_ days: Int) -> String {
        switch days {
        case 0: return "Il giorno stesso"
        case 1: return "1 giorno prima"
        case 7: return "1 settimana prima"
        case 14: return "2 settimane prima"
        case 30: return "1 mese prima"
        default: return "\(days) giorni prima"
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
