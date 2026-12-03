import SwiftUI
import FirebaseCore
import UserNotifications

@main
struct ScadoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: Session

    init() {
        // Firebase va configurato prima di creare la sessione.
        FirebaseApp.configure()
        _session = State(initialValue: Session())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(AppSettings.shared)
                .environment(QuickActions.shared)
                .tint(Palette.primary)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { BackgroundSync.schedule() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        BackgroundSync.register()
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // App aperta dall'azione rapida "Ho fatto la spesa" (pressione lunga sull'icona).
        if let item = options.shortcutItem { QuickActions.shared.handle(item) }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        QuickActions.shared.handle(shortcutItem)
        completionHandler(true)
    }
}

@Observable
final class QuickActions {
    static let shared = QuickActions()
    var openShopping = false

    func handle(_ item: UIApplicationShortcutItem) {
        if item.type == "it.scado.shopping" { openShopping = true }
    }
}
