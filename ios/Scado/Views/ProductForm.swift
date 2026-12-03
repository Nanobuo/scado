import SwiftUI

/// I due campi richiesti (nome + scadenza), la quantità e i promemoria.
struct ProductFormFields: View {
    @Binding var name: String
    @Binding var quantity: Int
    @Binding var epochDay: Int?
    @Binding var reminders: Set<Int>
    @Binding var showDatePicker: Bool
    var nameFocused: FocusState<Bool>.Binding
    var suggestions: [CatalogItem] = []
    var onSuggestion: ((CatalogItem) -> Void)? = nil
    var onScanBarcode: (() -> Void)? = nil
    var onScanDate: (() -> Void)? = nil
    var scanning: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text(Emoji.forName(name)).font(.title2)
                    TextField("Prodotto (es. latte, uova, mozzarella…)", text: $name)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.next)
                        .focused(nameFocused)
                        .onSubmit { showDatePicker = true }
                    if scanning {
                        ProgressView()
                    } else if let onScanBarcode {
                        Button(action: onScanBarcode) {
                            Image(systemName: "barcode.viewfinder").font(.title3)
                        }
                        .accessibilityLabel("Scansiona il codice a barre")
                    }
                }
                .fieldStyle()

                if !suggestions.isEmpty {
                    FlowLayout {
                        ForEach(suggestions) { item in
                            Chip(title: "\(Emoji.forName(item.name)) \(item.name)") { onSuggestion?(item) }
                        }
                    }
                }
            }

            Stepper(value: $quantity, in: 1...maxQuantity) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Quantità: \(quantity)")
                    Text("Confezioni con la stessa scadenza")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ExpiryDateField(epochDay: $epochDay, showPicker: $showDatePicker, onScanDate: onScanDate)

            Text("Avvisami").font(.subheadline.weight(.semibold))
            ReminderPicker(selected: $reminders)
        }
    }
}

struct ExpiryDateField: View {
    @Binding var epochDay: Int?
    @Binding var showPicker: Bool
    var onScanDate: (() -> Void)? = nil

    private var quickDates: [(label: String, day: Int)] {
        [
            ("Domani", Dates.plus(days: 1)),
            ("3 giorni", Dates.plus(days: 3)),
            ("1 settimana", Dates.plus(weeks: 1)),
            ("2 settimane", Dates.plus(weeks: 2)),
            ("1 mese", Dates.plus(months: 1)),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { showPicker = true } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Data di scadenza").font(.caption).foregroundStyle(.secondary)
                        if let epochDay {
                            Text(Dates.format(epochDay)).foregroundStyle(Color.primary)
                            Text(Dates.relative(epochDay)).font(.caption).foregroundStyle(Palette.primary)
                        } else {
                            Text("Tocca per scegliere").foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "calendar").foregroundStyle(Palette.primary)
                }
                .fieldStyle()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            FlowLayout {
                if let onScanDate {
                    Chip(title: "Leggi dalla confezione", systemImage: "camera", action: onScanDate)
                }
                ForEach(quickDates, id: \.label) { q in
                    Chip(title: q.label, selected: epochDay == q.day) { epochDay = q.day }
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            DatePickerSheet(initial: epochDay.map(Dates.date(fromEpochDay:)) ?? Date()) { date in
                epochDay = Dates.epochDay(of: date)
            }
        }
    }
}

/// Il calendario nativo di iOS.
private struct DatePickerSheet: View {
    @State private var draft: Date
    let onConfirm: (Date) -> Void
    @Environment(\.dismiss) private var dismiss

    init(initial: Date, onConfirm: @escaping (Date) -> Void) {
        _draft = State(initialValue: initial)
        self.onConfirm = onConfirm
    }

    var body: some View {
        NavigationStack {
            DatePicker("Data di scadenza", selection: $draft, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding(.horizontal)
                .navigationTitle("Data di scadenza")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("OK") {
                            onConfirm(draft)
                            dismiss()
                        }
                    }
                }
            Spacer(minLength: 0)
        }
        .presentationDetents([.large])
    }
}

struct ReminderPicker: View {
    @Binding var selected: Set<Int>
    @State private var showCustom = false
    @State private var customText = ""

    var body: some View {
        let options = Set(suggestedReminders).union(selected).sorted()
        FlowLayout {
            ForEach(options, id: \.self) { d in
                Chip(title: Dates.reminderLabel(d), selected: selected.contains(d)) {
                    if selected.contains(d) { selected.remove(d) } else { selected.insert(d) }
                }
            }
            Chip(title: "Altro…", systemImage: "plus") {
                customText = ""
                showCustom = true
            }
        }
        .alert("Promemoria personalizzato", isPresented: $showCustom) {
            TextField("Giorni prima della scadenza", text: $customText)
                .keyboardType(.numberPad)
            Button("Aggiungi") {
                if let v = Int(customText), (0...365).contains(v) { selected.insert(v) }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Quanti giorni prima della scadenza vuoi essere avvisato?")
        }
    }
}
