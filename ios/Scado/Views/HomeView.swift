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
            ToolbarItem(placement: .topBarTrailing) {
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
                onSave: { name, day, reminders, quantity in
                    store.update(p, name: name, epochDay: day, reminders: reminders, quantity: quantity)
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
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                if p.quantity > 1 {
                                    Button { useOne(p) } label: { Label("Usa uno", systemImage: "minus.circle") }
                                        .tint(.orange)
                                } else {
                                    Button(role: .destructive) { removeWithUndo(p) } label: {
                                        Label("Finito", systemImage: "trash")
                                    }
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

    /// Scorrendo si consuma una confezione; l'ultima toglie il prodotto.
    private func useOne(_ p: Product) {
        guard p.quantity > 1 else { removeWithUndo(p); return }
        let left = p.quantity - 1
        store.setQuantity(p, left)
        toast = ToastData(message: "\(p.name): una in meno, ne restano \(left)") {
            store.setQuantity(p, p.quantity)
        }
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
    let onSave: (_ name: String, _ epochDay: Int, _ reminders: Set<Int>, _ quantity: Int) -> Void
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var quantity: Int
    @State private var epochDay: Int?
    @State private var reminders: Set<Int>
    @State private var showDatePicker = false
    @FocusState private var nameFocused: Bool

    init(product: Product,
         onSave: @escaping (String, Int, Set<Int>, Int) -> Void,
         onRemove: @escaping () -> Void) {
        self.product = product
        self.onSave = onSave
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
                    Button(role: .destructive) {
                        onRemove()
                        dismiss()
                    } label: {
                        Label("Finito / buttato", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
            }
            .background(Palette.background)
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
