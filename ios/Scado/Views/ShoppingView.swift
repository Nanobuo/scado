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
    @State private var barcode: String?
    @State private var scanner: ScannerSheet.Mode?
    @State private var looking = false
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
                        nameFocused: $nameFocused,
                        suggestions: store.catalog.matching(name),
                        onSuggestion: { item in
                            name = item.name
                            if epochDay == nil { epochDay = store.suggestedDay(item) }
                        },
                        onScanBarcode: { scanner = .barcode },
                        onScanDate: { scanner = .date },
                        scanning: looking
                    )
                    .padding(16)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 20))

                    if let list = store.shopping, !list.isEmpty {
                        Text("Dalla lista della spesa")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.primary)
                        FlowLayout {
                            ForEach(list) { item in
                                Chip(title: "\(Emoji.forName(item.name)) \(item.label)") {
                                    name = item.name
                                    barcode = nil
                                    quantity = item.quantity
                                    if epochDay == nil, let known = store.catalogItem(named: item.name) {
                                        epochDay = store.suggestedDay(known)
                                    }
                                }
                            }
                        }
                    }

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
            .onChange(of: name) { _, new in if new.trimmed.isEmpty { barcode = nil } }
            .sheet(item: $scanner) { mode in
                ScannerSheet(
                    mode: mode,
                    onBarcode: { code in
                        looking = true
                        Task {
                            let result = await store.lookupBarcode(code)
                            looking = false
                            barcode = code
                            if let n = result.name {
                                name = n
                            } else {
                                toast = ToastData(message: "Prodotto non trovato: scrivi tu il nome, la prossima volta lo ricorderò.")
                            }
                            if epochDay == nil, let day = result.day { epochDay = day }
                        }
                    },
                    onDate: { day in epochDay = day }
                )
            }
        }
    }

    private func commit() {
        guard let day = epochDay else { return }
        let n = name.trimmed
        guard !n.isEmpty else { return }
        store.add(name: n, epochDay: day, reminders: reminders.wrappedValue, quantity: quantity, barcode: barcode)
        let label = productLabel(n, quantity)
        added.append(label)
        name = ""
        barcode = nil
        quantity = 1
        epochDay = nil
        customReminders = nil
        toast = ToastData(message: "\(Emoji.forName(n)) \(label) nel frigo")
        nameFocused = true
    }
}

extension ScannerSheet.Mode: Identifiable {
    var id: Self { self }
}
