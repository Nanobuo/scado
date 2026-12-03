import SwiftUI

/// La lista della spesa condivisa: la vedono e la modificano tutti i membri del frigo.
struct ShoppingListView: View {
    @Environment(FridgeStore.self) private var store
    @Binding var showShopping: Bool
    @State private var text = ""
    @State private var toast: ToastData?
    @FocusState private var focused: Bool

    /// Idee: ciò che compriamo spesso e che ora non è né in frigo né in lista.
    private var ideas: [CatalogItem] {
        let listed = Set((store.shopping ?? []).map { catalogKey($0.name) })
        if text.trimmed.isEmpty {
            let inFridge = Set((store.products ?? []).map { catalogKey($0.name) })
            return Array(store.catalog.filter { $0.count >= 2 && !listed.contains($0.key) && !inFridge.contains($0.key) }.prefix(8))
        }
        return store.catalog.matching(text, limit: 6).filter { !listed.contains($0.key) }
    }

    var body: some View {
        Group {
            if let items = store.shopping {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("La lista è vuota", systemImage: "list.bullet.clipboard")
                    } description: {
                        Text("Scrivi qui sotto cosa manca: lo vedranno tutti quelli del frigo. Quando finisci un prodotto lo aggiungo io.")
                    }
                } else {
                    List {
                        ForEach(items) { item in row(item).listRowBackground(Palette.card) }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.background)
        .navigationTitle("Lista della spesa")
        .toolbar {
            if !(store.shopping ?? []).isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showShopping = true } label: { Label("Ho fatto la spesa", systemImage: "cart.fill") }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                if !ideas.isEmpty {
                    FlowLayout {
                        ForEach(ideas) { idea in
                            Chip(title: "\(Emoji.forName(idea.name)) \(idea.name)") { add(idea.name) }
                        }
                    }
                }
                HStack {
                    TextField("Cosa manca?", text: $text)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.done)
                        .focused($focused)
                        .onSubmit { add(text) }
                        .fieldStyle()
                    Button { add(text) } label: {
                        Image(systemName: "plus.circle.fill").font(.title)
                    }
                    .disabled(text.trimmed.isEmpty)
                    .accessibilityLabel("Aggiungi")
                }
            }
            .padding()
            .background(.bar)
        }
        .overlay(alignment: .bottom) {
            ToastView(toast: $toast).padding(.bottom, 120)
        }
    }

    private func row(_ item: ShoppingItem) -> some View {
        HStack(spacing: 12) {
            Button { tick(item) } label: {
                Image(systemName: "circle").font(.title3).foregroundStyle(Palette.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Preso")
            Text(Emoji.forName(item.name)).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.headline)
                if let by = item.addedByName {
                    Text("da \(by)").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Stepper("\(item.quantity)", value: Binding(
                get: { item.quantity },
                set: { store.setListQuantity(item, $0) }
            ), in: 1...maxQuantity)
            .fixedSize()
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { tick(item) } label: { Label("Preso", systemImage: "checkmark") }
                .tint(Palette.primary)
        }
    }

    private func add(_ name: String) {
        guard !name.trimmed.isEmpty else { return }
        store.addToList(name)
        text = ""
    }

    private func tick(_ item: ShoppingItem) {
        store.removeFromList(item)
        toast = ToastData(message: "\(item.label) preso") { store.restoreListItem(item) }
    }
}
