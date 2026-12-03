import SwiftUI

private struct Section_: Identifiable {
    let title: String
    let items: [Product]
    var id: String { title }
}

private func sections(_ products: [Product]) -> [Section_] {
    let titles = ["Scaduti", "Oggi e domani", "Entro una settimana", "Più avanti"]
    let groups = Dictionary(grouping: products) { p -> Int in
        let d = Dates.daysLeft(p.expiryEpochDay)
        if d < 0 { return 0 }
        if d <= 1 { return 1 }
        if d <= 7 { return 2 }
        return 3
    }
    return (0..<4).compactMap { i in groups[i].map { Section_(title: titles[i], items: $0) } }
}

struct HomeView: View {
    @Environment(FridgeStore.self) private var store
    @Binding var showShopping: Bool
    @State private var editing: Product?
    @State private var toast: ToastData?

    var body: some View {
        Group {
            if let products = store.products {
                if products.isEmpty {
                    EmptyFridgeView { showShopping = true }
                } else {
                    productList(products)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.background)
        .navigationTitle(store.household?.name ?? "Il nostro frigo")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink { ShoppingListView(showShopping: $showShopping) } label: {
                    Image(systemName: "list.bullet.clipboard")
                        .overlay(alignment: .topTrailing) {
                            let count = store.shopping?.count ?? 0
                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .background(Color.red, in: Capsule())
                                    .offset(x: 9, y: -8)
                            }
                        }
                }
                .accessibilityLabel("Lista della spesa")
                NavigationLink { StatsView() } label: {
                    Image(systemName: "chart.bar")
                }
                .accessibilityLabel("Statistiche")
                NavigationLink { SettingsView() } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Impostazioni")
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button { showShopping = true } label: {
                    Label("Ho fatto la spesa", systemImage: "cart.fill")
                        .font(.headline)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .overlay(alignment: .bottom) {
            ToastView(toast: $toast).padding(.bottom, 80)
        }
        .sheet(item: $editing) { p in
            EditProductView(
                product: p,
                openedDaysHint: store.openedDays(for: p),
                onSave: { name, day, reminders, quantity in
                    store.update(p, name: name, epochDay: day, reminders: reminders, quantity: quantity)
                },
                onConsume: { consume(p, $0) },
                onOpened: { days in
                    store.markOpened(p, days: days)
                    toast = ToastData(message: "\(p.name) aperto: consumalo entro \(Dates.relativeDays(days))")
                },
                onRemove: { removeWithUndo(p) }
            )
        }
    }

    private func productList(_ products: [Product]) -> some View {
        List {
            ForEach(sections(products)) { section in
                Section {
                    ForEach(section.items) { p in
                        ProductRow(product: p)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = p }
                            // Verso destra = mangiato, verso sinistra = buttato.
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button { consume(p, .eaten) } label: {
                                    Label("Mangiato", systemImage: "fork.knife")
                                }
                                .tint(Palette.primary)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { consume(p, .wasted) } label: {
                                    Label("Buttato", systemImage: "trash")
                                }
                            }
                            .listRowBackground(Palette.card)
                    }
                } header: {
                    Text("\(section.title) · \(section.items.count)")
                        .foregroundStyle(Palette.primary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 80, for: .scrollContent)
    }

    private func removeWithUndo(_ p: Product) {
        store.delete(p)
        toast = ToastData(message: "\(p.label) tolto dal frigo") { store.restore(p) }
    }

    /// Mangiato o buttato: si consuma una confezione, con "Annulla".
    private func consume(_ p: Product, _ outcome: Outcome) {
        let undo = store.consume(p, outcome)
        let left = p.quantity - 1
        let verb = outcome == .eaten ? "mangiato" : "buttato"
        let message: String
        if left > 0 {
            message = "\(p.name) \(verb), ne restano \(left)"
        } else if outcome == .eaten {
            message = "\(Emoji.forName(p.name)) \(p.name) finito. Buon appetito!"
        } else {
            message = "\(p.name) buttato"
        }
        toast = ToastData(message: message, undo: undo)
    }
}

struct ProductRow: View {
    let product: Product

    var body: some View {
        let color = Palette.urgency(Dates.daysLeft(product.expiryEpochDay))
        HStack(spacing: 14) {
            Text(Emoji.forName(product.name))
                .font(.title2)
                .frame(width: 46, height: 46)
                .background(color.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(product.name).font(.headline).lineLimit(1)
                    if product.quantity > 1 {
                        Text("×\(product.quantity)").font(.headline.bold()).foregroundStyle(Palette.primary)
                    }
                }
                if product.isOpened {
                    Text("aperto")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 1)
                        .background(Palette.secondaryContainer, in: Capsule())
                }
                Text(Dates.format(product.expiryEpochDay) + (product.addedByName.map { " · \($0)" } ?? ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(Dates.shortRelative(product.expiryEpochDay))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(color.opacity(0.15), in: Capsule())
        }
        .padding(.vertical, 4)
    }
}

struct EditProductView: View {
    let product: Product
    let openedDaysHint: Int?
    let onSave: (_ name: String, _ epochDay: Int, _ reminders: Set<Int>, _ quantity: Int) -> Void
    let onConsume: (Outcome) -> Void
    let onOpened: (Int) -> Void
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var quantity: Int
    @State private var epochDay: Int?
    @State private var reminders: Set<Int>
    @State private var showDatePicker = false
    @State private var askOpened = false
    @FocusState private var nameFocused: Bool

    init(product: Product,
         openedDaysHint: Int?,
         onSave: @escaping (String, Int, Set<Int>, Int) -> Void,
         onConsume: @escaping (Outcome) -> Void,
         onOpened: @escaping (Int) -> Void,
         onRemove: @escaping () -> Void) {
        self.product = product
        self.openedDaysHint = openedDaysHint
        self.onSave = onSave
        self.onConsume = onConsume
        self.onOpened = onOpened
        self.onRemove = onRemove
        _name = State(initialValue: product.name)
        _quantity = State(initialValue: product.quantity)
        _epochDay = State(initialValue: product.expiryEpochDay)
        _reminders = State(initialValue: Set(product.reminderDays))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ProductFormFields(
                        name: $name, quantity: $quantity, epochDay: $epochDay,
                        reminders: $reminders, showDatePicker: $showDatePicker,
                        nameFocused: $nameFocused
                    )
                    if reminders.isEmpty {
                        Text("Nessun promemoria: non riceverai notifiche per questo prodotto.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    let one = product.quantity > 1 ? " (1)" : ""
                    HStack(spacing: 12) {
                        Button {
                            onConsume(.eaten)
                            dismiss()
                        } label: {
                            Label("Mangiato\(one)", systemImage: "fork.knife")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        Button(role: .destructive) {
                            onConsume(.wasted)
                            dismiss()
                        } label: {
                            Label("Buttato\(one)", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                    }
                    HStack(spacing: 12) {
                        if !product.isOpened {
                            Button { askOpened = true } label: {
                                Label("L'ho aperto", systemImage: "takeoutbag.and.cup.and.straw")
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.bordered)
                        }
                        Button {
                            onRemove()
                            dismiss()
                        } label: {
                            Text("Elimina").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .foregroundStyle(.secondary)
                    }
                    if let opened = product.openedEpochDay {
                        Text("Aperto \(Dates.format(opened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .background(Palette.background)
            .sheet(isPresented: $askOpened) {
                OpenedSheet(productName: product.name, hint: openedDaysHint) { days in
                    onOpened(days)
                    dismiss()
                }
            }
            .navigationTitle("Modifica prodotto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        if let day = epochDay { onSave(name.trimmed, day, reminders, quantity) }
                        dismiss()
                    }
                    .disabled(name.trimmed.isEmpty || epochDay == nil)
                }
            }
        }
    }
}

/// Una volta aperto, entro quanti giorni va consumato?
private struct OpenedSheet: View {
    let productName: String
    let onConfirm: (Int) -> Void
    private let options: [Int]
    @State private var selected: Int
    @Environment(\.dismiss) private var dismiss

    init(productName: String, hint: Int?, onConfirm: @escaping (Int) -> Void) {
        self.productName = productName
        self.onConfirm = onConfirm
        options = Array(Set([1, 2, 3, 4, 5, 7, 14, 30] + (hint.map { [$0] } ?? []))).sorted()
        _selected = State(initialValue: hint ?? Emoji.openedDaysGuess(productName))
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Una volta aperto, entro quando va consumato? Sposto la scadenza e le notifiche.")
                    .foregroundStyle(.secondary)
                FlowLayout {
                    ForEach(options, id: \.self) { d in
                        Chip(title: Dates.relativeDays(d), selected: d == selected) { selected = d }
                    }
                }
                Spacer()
            }
            .padding()
            .navigationTitle("L'hai aperto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Conferma") {
                        dismiss()
                        onConfirm(selected)
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
