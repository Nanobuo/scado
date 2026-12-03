import Foundation
import FirebaseAuth
import FirebaseFirestore

/// Decide quale schermata mostrare: accesso, scelta del frigo, oppure l'app.
@Observable
final class Session {
    struct Me: Equatable {
        let uid: String
        var name: String
        let email: String?
    }

    enum State: Equatable {
        case loading
        case signedOut
        case noHousehold(Me)
        case ready(Me, householdId: String)
    }

    private(set) var state: State = .loading

    @ObservationIgnored private var authHandle: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private var userListener: ListenerRegistration?

    init() {
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            self?.onAuthChange(user)
        }
    }

    private func onAuthChange(_ user: User?) {
        userListener?.remove()
        userListener = nil
        guard let user else {
            state = .signedOut
            return
        }
        userListener = FirebaseService.listenUser(user.uid) { [weak self] name, householdId in
            let fallback = user.email?.components(separatedBy: "@").first ?? "Io"
            let me = Me(uid: user.uid, name: name ?? user.displayName ?? fallback, email: user.email)
            if let householdId {
                self?.state = .ready(me, householdId: householdId)
            } else {
                self?.state = .noHousehold(me)
            }
        }
    }

    func signOut() {
        ReminderScheduler.cancelAll()
        try? Auth.auth().signOut()
    }
}
