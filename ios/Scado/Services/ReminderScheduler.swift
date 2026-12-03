import Foundation
import UserNotifications

/// Trasforma la lista dei prodotti in notifiche locali programmate.
/// È idempotente: aggiunge ciò che manca e cancella ciò che non serve più.
enum ReminderScheduler {
    private static let prefix = "rem_"
    private static let summaryPrefix = "sum_"
    /// iOS conserva al massimo 64 notifiche in attesa: tengo le più vicine.
    private static let limit = 60
    /// Giorni di riepilogo programmati in anticipo (si aggiornano a ogni modifica).
    private static let summaryDays = 7

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func sync(hid: String, products: [Product], hour: Int, minute: Int, dailySummary: Bool) {
        let now = Date()
        var wanted: [(date: Date, request: UNNotificationRequest)] = []
        let summaries = dailySummary ? summaryRequests(products: products, hour: hour, minute: minute, now: now) : []

        for p in products {
            for daysBefore in Set(p.reminderDays) {
                var comps = Dates.components(epochDay: p.expiryEpochDay - daysBefore)
                comps.hour = hour
                comps.minute = minute
                guard let fire = Dates.local.date(from: comps), fire > now else { continue }

                // L'identificatore contiene tutto ciò che determina orario e testo:
                // se qualcosa cambia, la vecchia notifica viene sostituita.
                let id = "\(prefix)\(hid)_\(p.id)_\(p.expiryEpochDay)_\(daysBefore)_\(hour)_\(minute)_" +
                    "\(p.quantity)_\(stableHash(p.name))"

                let content = UNMutableNotificationContent()
                content.title = "\(Emoji.forName(p.name)) \(p.label)"
                content.body = "\(Dates.relative(p.expiryEpochDay)) · \(Dates.format(p.expiryEpochDay))"
                content.sound = .default
                content.threadIdentifier = "scadenze"

                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                wanted.append((fire, UNNotificationRequest(identifier: id, content: content, trigger: trigger)))
            }
        }

        let chosen = wanted.sorted { $0.date < $1.date }.prefix(limit - summaries.count).map(\.request) + summaries
        let chosenIds = Set(chosen.map(\.identifier))
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let pendingIds = Set(pending.map(\.identifier).filter { $0.hasPrefix(prefix) || $0.hasPrefix(summaryPrefix) })
            let stale = pendingIds.subtracting(chosenIds)
            if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: Array(stale)) }
            for request in chosen where !pendingIds.contains(request.identifier) {
                center.add(request, withCompletionHandler: nil)
            }
        }
    }

    /// Riepilogo quotidiano: per i prossimi giorni, cosa sarà scaduto o scadrà entro 3 giorni.
    private static func summaryRequests(products: [Product], hour: Int, minute: Int, now: Date) -> [UNNotificationRequest] {
        var result: [UNNotificationRequest] = []
        for offset in 0..<summaryDays {
            let day = Dates.today + offset
            var comps = Dates.components(epochDay: day)
            comps.hour = hour
            comps.minute = minute
            guard let fire = Dates.local.date(from: comps), fire > now else { continue }
            let soon = products.filter { $0.expiryEpochDay - day <= 3 }.sorted { $0.expiryEpochDay < $1.expiryEpochDay }
            guard !soon.isEmpty else { continue }
            let expired = soon.filter { $0.expiryEpochDay < day }.count
            let today = soon.filter { $0.expiryEpochDay == day }.count
            let next = soon.count - expired - today
            var parts: [String] = []
            if expired > 0 { parts.append("\(expired) scadut\(expired == 1 ? "o" : "i")") }
            if today > 0 { parts.append("\(today) oggi") }
            if next > 0 { parts.append("\(next) nei prossimi giorni") }
            let lines = soon.prefix(8).map { p -> String in
                let d = p.expiryEpochDay - day
                let when = d < 0 ? "scaduto" : d == 0 ? "oggi" : d == 1 ? "domani" : "\(d) gg"
                return "\(p.label) · \(when)"
            }
            let content = UNMutableNotificationContent()
            content.title = "Nel frigo: " + parts.joined(separator: ", ")
            content.body = lines.joined(separator: "\n") + (soon.count > 8 ? "\ne altri \(soon.count - 8)" : "")
            content.sound = .default
            content.threadIdentifier = "riepilogo"
            let id = "\(summaryPrefix)\(day)_\(hour)_\(minute)_\(stableHash(content.title + content.body))"
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            result.append(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
        return result
    }

    static func cancelAll() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ids = pending.map(\.identifier).filter { $0.hasPrefix(prefix) || $0.hasPrefix(summaryPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    /// Hash che non cambia tra un avvio e l'altro (String.hashValue invece sì).
    private static func stableHash(_ s: String) -> String {
        var h: UInt64 = 5381
        for b in s.utf8 { h = (h &* 33) &+ UInt64(b) }
        return String(h, radix: 36)
    }
}

/// Mostra le notifiche anche quando l'app è aperta.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
