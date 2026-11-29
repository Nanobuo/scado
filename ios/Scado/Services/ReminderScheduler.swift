import Foundation
import UserNotifications

/// Trasforma la lista dei prodotti in notifiche locali programmate.
/// È idempotente: aggiunge ciò che manca e cancella ciò che non serve più.
enum ReminderScheduler {
    private static let prefix = "rem_"
    /// iOS conserva al massimo 64 notifiche in attesa: tengo le più vicine.
    private static let limit = 60

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func sync(hid: String, products: [Product], hour: Int, minute: Int) {
        let now = Date()
        var wanted: [(date: Date, request: UNNotificationRequest)] = []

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

        let chosen = wanted.sorted { $0.date < $1.date }.prefix(limit).map(\.request)
        let chosenIds = Set(chosen.map(\.identifier))
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let pendingIds = Set(pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            let stale = pendingIds.subtracting(chosenIds)
            if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: Array(stale)) }
            for request in chosen where !pendingIds.contains(request.identifier) {
                center.add(request, withCompletionHandler: nil)
            }
        }
    }

    static func cancelAll() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ids = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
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
