import BackgroundTasks
import FirebaseAuth
import Foundation

/// Quando iOS lo permette, riscarica i prodotti in background e riprogramma le
/// notifiche, così i prodotti aggiunti dall'altro telefono vengono ricordati
/// anche se l'app non è stata aperta.
enum BackgroundSync {
    static let taskId = "it.scado.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refresh)
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskId)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task {
            guard let uid = Auth.auth().currentUser?.uid else {
                task.setTaskCompleted(success: true)
                return
            }
            do {
                if let hid = try await FirebaseService.fetchHouseholdId(uid) {
                    let products = try await FirebaseService.fetchProducts(hid)
                    let s = AppSettings.shared
                    ReminderScheduler.sync(hid: hid, products: products, hour: s.notifyHour, minute: s.notifyMinute,
                                           dailySummary: s.dailySummary)
                } else {
                    ReminderScheduler.cancelAll()
                }
                task.setTaskCompleted(success: true)
            } catch {
                task.setTaskCompleted(success: false)
            }
        }
        task.expirationHandler = { work.cancel() }
    }
}
