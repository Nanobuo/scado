import SwiftUI

/// Il "rientro dalla spesa": un prodotto alla volta, poi subito il successivo.
struct ShoppingView: View {
    @Environment(FridgeStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var quantity = 1
    @State private var epochDay: Int?
    /// nil = usa i promemoria suggeriti nelle impostazioni
    @State private var customReminders: Set<Int>?
    @State private var showDatePicker = false
    @State private var added: [String] = []
    @State private var toast: ToastData?
    @FocusState private var nameFocused: Bool

    private var reminders: Binding<Set<Int>> {
        Binding(
            get: { customReminders ?? settings.defaultReminderDays },
            set: { customReminders = $0 }
        )
    }

    private var canAdd: Bool { !name.trimmed.isEmpty && epochDay != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Prodotto n° \(added.count + 1)").font(.title2.bold())
                        Text("Dimmi cosa hai comprato e quando scade, uno alla volta.")
                            .foregroundStyle(.secondary)
                    }
                    ProductFormFields(
                        name: $name, quantity: $quantity, epochDay: $epochDay,
                        reminders: reminders, showDatePicker: $showDatePicker,
                        nameFocused: $nameFocused
                    )
                    .padding(16)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 20))

                    if !added.isEmpty {
                        Text("Già nel frigo (\(added.count))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.primary)
                        FlowLayout {
                            ForEach(Array(added.reversed().enumerated()), id: \.offset) { _, item in
                                Text("\(Emoji.forName(item)) \(item)")
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Palette.secondaryContainer, in: Capsule())
                            }
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background)
            .navigationTitle("Spesa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button {
                        if canAdd { commit() }
                        dismiss()
                    } label: {
                        Text(canAdd ? "Aggiungi e finisci" : "Ho finito")
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    Button(action: commit) {
                        Text("Avanti").frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canAdd)
                }
                .padding()
                .background(.bar)
            }
            .overlay(alignment: .bottom) {
                ToastView(toast: $toast).padding(.bottom, 90)
            }
            .onAppear { nameFocused = true }
        }
    }

    private func commit() {
        guard let day = epochDay else { return }
        let n = name.trimmed
        guard !n.isEmpty else { return }
        store.add(name: n, epochDay: day, reminders: reminders.wrappedValue, quantity: quantity)
        let label = productLabel(n, quantity)
        added.append(label)
        name = ""
        quantity = 1
        epochDay = nil
        customReminders = nil
        toast = ToastData(message: "\(Emoji.forName(n)) \(label) nel frigo")
        nameFocused = true
    }
}
