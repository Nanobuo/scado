import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(FridgeStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(AppSettings.self) private var settings

    @State private var renamingFridge = false
    @State private var renamingMe = false
    @State private var confirmLeave = false
    @State private var newName = ""
    @State private var copied = false
    @State private var error: String?

    private var notifyTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: settings.notifyHour, minute: settings.notifyMinute,
                                      second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings.notifyHour = c.hour ?? 9
                settings.notifyMinute = c.minute ?? 0
            }
        )
    }

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section("Il tuo frigo") {
                if let h = store.household {
                    HStack {
                        Label(h.name, systemImage: "refrigerator").font(.headline)
                        Spacer()
                        Button {
                            newName = h.name
                            renamingFridge = true
                        } label: { Image(systemName: "pencil") }
                        .accessibilityLabel("Rinomina il frigo")
                    }
                    Label(h.memberNames.values.sorted().joined(separator: ", "), systemImage: "person.2")
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Codice invito").font(.caption).foregroundStyle(.secondary)
                        Text(spaced(h.inviteCode))
                            .font(.system(size: 32, weight: .bold, design: .monospaced))
                            .textSelection(.enabled)
                        Text("Chi ha questo codice può entrare nel frigo e vederne il contenuto. Condividilo solo con chi vive con te.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    ShareLink(item: "Entra nel nostro frigo «\(h.name)» su Scado! Codice invito: \(h.inviteCode)") {
                        Label("Invita", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        UIPasteboard.general.string = h.inviteCode
                        copied = true
                    } label: {
                        Label(copied ? "Codice copiato" : "Copia codice", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                } else {
                    ProgressView()
                }
            }

            Section {
                ReminderPicker(selected: $settings.defaultReminderDays)
                    .padding(.vertical, 4)
                DatePicker("Orario delle notifiche", selection: notifyTime, displayedComponents: .hourAndMinute)
                Toggle(isOn: $settings.dailySummary) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Riepilogo quotidiano")
                        Text("Una notifica al giorno, a quest'ora, con ciò che scade nei prossimi giorni")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Promemoria")
            } footer: {
                Text("Avvisi proposti per ogni nuovo prodotto (puoi sempre cambiarli prodotto per prodotto).")
            }

            Section("Lista della spesa") {
                Toggle(isOn: $settings.autoAddToList) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aggiungi ciò che finisce")
                        Text("Quando mangiate o buttate l'ultima confezione, il prodotto va in lista")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Aspetto") {
                Picker("Tema", selection: $settings.themeMode) {
                    ForEach(ThemeMode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("Account") {
                Button {
                    newName = store.me.name
                    renamingMe = true
                } label: {
                    HStack {
                        Label {
                            VStack(alignment: .leading) {
                                Text(store.me.name)
                                if let email = store.me.email {
                                    Text(email).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } icon: {
                            Image(systemName: "person.circle")
                        }
                        Spacer()
                        Image(systemName: "pencil").foregroundStyle(Palette.primary)
                    }
                }
                .foregroundStyle(Color.primary)
                Button("Esci da questo frigo", role: .destructive) { confirmLeave = true }
                Button("Esci dall'account") { session.signOut() }
            }

            Section("App") {
                LabeledContent("Versione", value: Bundle.main.versionString)
            }

            if let error {
                Section { Text(error).foregroundStyle(.red) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .navigationTitle("Impostazioni")
        .onChange(of: settings.notifyHour) { store.reschedule() }
        .onChange(of: settings.notifyMinute) { store.reschedule() }
        .onChange(of: settings.dailySummary) { store.reschedule() }
        .alert("Rinomina il frigo", isPresented: $renamingFridge) {
            TextField("Nome del frigo", text: $newName)
            Button("Salva") { store.renameFridge(newName) }
            Button("Annulla", role: .cancel) {}
        }
        .alert("Il tuo nome", isPresented: $renamingMe) {
            TextField("Nome", text: $newName)
            Button("Salva") { store.renameMe(newName) }
            Button("Annulla", role: .cancel) {}
        }
        .confirmationDialog("Uscire dal frigo?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Esci dal frigo", role: .destructive) {
                Task {
                    do { try await store.leave() } catch { self.error = error.localizedDescription }
                }
            }
        } message: {
            Text("Non vedrai più i prodotti e non riceverai più le notifiche di questo frigo.")
        }
    }

    private func spaced(_ code: String) -> String {
        guard code.count == 6 else { return code }
        return "\(code.prefix(3)) \(code.suffix(3))"
    }
}
