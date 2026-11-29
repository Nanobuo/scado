import SwiftUI

struct RootView: View {
    @Environment(Session.self) private var session
    @Environment(AppSettings.self) private var settings

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            switch session.state {
            case .loading:
                ProgressView()
            case .signedOut:
                AuthView()
            case .noHousehold(let me):
                HouseholdSetupView(me: me)
            case .ready(let me, let hid):
                FridgeRootView(me: me, hid: hid)
                    .id("\(me.uid)_\(hid)")
            }
        }
        .onChange(of: settings.themeMode, initial: true) { _, mode in
            ThemeApplier.apply(mode)
        }
        .task { ThemeApplier.apply(settings.themeMode) }
    }
}

struct FridgeRootView: View {
    let me: Session.Me
    @State private var store: FridgeStore
    @State private var showShopping = false
    @Environment(QuickActions.self) private var quickActions

    init(me: Session.Me, hid: String) {
        self.me = me
        _store = State(initialValue: FridgeStore(me: me, hid: hid))
    }

    var body: some View {
        NavigationStack {
            HomeView(showShopping: $showShopping)
        }
        .environment(store)
        .fullScreenCover(isPresented: $showShopping) {
            ShoppingView().environment(store)
        }
        // Il nome può cambiare anche da un altro telefono.
        .onChange(of: me.name) { _, name in store.me.name = name }
        .onChange(of: quickActions.openShopping, initial: true) { _, open in
            if open {
                showShopping = true
                quickActions.openShopping = false
            }
        }
        .task { ReminderScheduler.requestPermission() }
    }
}
