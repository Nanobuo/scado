import SwiftUI

private struct Logo: View {
    let subtitle: String
    var body: some View {
        VStack(spacing: 6) {
            Text("🧊").font(.system(size: 72))
            Text("Scado")
                .font(.largeTitle.bold())
                .foregroundStyle(Palette.primary)
            Text(subtitle)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }
}

struct AuthView: View {
    @State private var register = false
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var loading = false
    @State private var error: String?

    private var valid: Bool {
        email.contains("@") && password.count >= 6 && (!register || !name.trimmed.isEmpty)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Logo(subtitle: "Il frigo condiviso che ti ricorda le scadenze")
                    .padding(.bottom, 16)
                if register {
                    TextField("Il tuo nome", text: $name)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .fieldStyle()
                }
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .fieldStyle()
                SecureField(register ? "Password (almeno 6 caratteri)" : "Password", text: $password)
                    .textContentType(register ? .newPassword : .password)
                    .submitLabel(.go)
                    .onSubmit(submit)
                    .fieldStyle()
                if let error {
                    Text(error).foregroundStyle(.red).multilineTextAlignment(.center)
                }
                Button(action: submit) {
                    Group {
                        if loading { ProgressView().tint(.white) } else { Text(register ? "Crea account" : "Accedi") }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!valid || loading)
                Button(register ? "Hai già un account? Accedi" : "Prima volta? Crea un account") {
                    register.toggle()
                    error = nil
                }
            }
            .padding(24)
            .containerRelativeFrame(.vertical, alignment: .center)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func submit() {
        guard valid, !loading else { return }
        loading = true
        error = nil
        Task {
            do {
                if register {
                    try await FirebaseService.register(name: name, email: email, password: password)
                } else {
                    try await FirebaseService.signIn(email: email, password: password)
                }
            } catch {
                self.error = FirebaseService.describe(error)
            }
            loading = false
        }
    }
}

struct HouseholdSetupView: View {
    let me: Session.Me
    @Environment(Session.self) private var session
    @State private var fridgeName = ""
    @State private var code = ""
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Logo(subtitle: "Ciao \(me.name)! Ogni famiglia ha il suo frigo: creane uno o entra in quello di casa.")

                VStack(alignment: .leading, spacing: 12) {
                    Text("Crea un nuovo frigo").font(.headline)
                    TextField("Nome del frigo", text: $fridgeName).fieldStyle()
                    Button {
                        run { _ = try await FirebaseService.createHousehold(uid: me.uid, userName: me.name, name: fridgeName) }
                    } label: {
                        Text("Crea").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(loading || fridgeName.trimmed.isEmpty)
                }
                .padding(20)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 20))

                VStack(alignment: .leading, spacing: 12) {
                    Text("Hai un codice invito?").font(.headline)
                    TextField("Codice di 6 caratteri", text: $code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .fieldStyle()
                        .onChange(of: code) { _, new in
                            let clean = String(new.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                            if clean != new { code = clean }
                        }
                    Button {
                        run { try await FirebaseService.joinHousehold(uid: me.uid, userName: me.name, code: code) }
                    } label: {
                        Text("Entra nel frigo").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    .disabled(loading || code.count != 6)
                }
                .padding(20)
                .background(Palette.secondaryContainer, in: RoundedRectangle(cornerRadius: 20))

                if loading { ProgressView() }
                if let error { Text(error).foregroundStyle(.red).multilineTextAlignment(.center) }
                Button("Esci dall'account") { session.signOut() }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { if fridgeName.isEmpty { fridgeName = "Casa di \(me.name)" } }
    }

    private func run(_ block: @escaping () async throws -> Void) {
        loading = true
        error = nil
        Task {
            do { try await block() } catch { self.error = error.localizedDescription }
            loading = false
        }
    }
}
