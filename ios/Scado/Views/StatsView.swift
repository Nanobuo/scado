import Charts
import SwiftUI

/// Mangiato o buttato: quanto stiamo sprecando, mese per mese.
struct StatsView: View {
    @Environment(FridgeStore.self) private var store

    var body: some View {
        Group {
            if let events = store.events {
                if events.isEmpty {
                    ContentUnavailableView {
                        Label("Ancora nessun dato", systemImage: "chart.bar")
                    } description: {
                        Text("Scorri un prodotto verso destra quando lo mangiate e verso sinistra quando lo buttate: qui vedrai quanto riuscite a non sprecare.")
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            MonthSummary(events: events)
                            MonthsChart(events: events)
                            TopList(title: "Buttati più spesso", events: events.filter { $0.outcome == .wasted }, color: .red)
                            TopList(title: "I più mangiati", events: events.filter { $0.outcome == .eaten }, color: Palette.primary)
                            Text("Dati degli ultimi sei mesi, condivisi da tutto il frigo.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.background)
        .navigationTitle("Mangiato o buttato")
    }
}

/// Anno e mese di un giorno.
private func yearMonth(_ epochDay: Int) -> Int {
    let c = Dates.components(epochDay: epochDay)
    return (c.year ?? 0) * 12 + (c.month ?? 1) - 1
}

private func monthName(_ ym: Int, short: Bool) -> String {
    var c = DateComponents()
    c.year = ym / 12
    c.month = ym % 12 + 1
    c.day = 1
    let f = DateFormatter()
    f.locale = Locale(identifier: "it_IT")
    f.dateFormat = short ? "MMM" : "LLLL"
    return f.string(from: Dates.local.date(from: c) ?? Date()).capitalizedFirst
}

private func total(_ events: [ConsumptionEvent], _ outcome: Outcome) -> Int {
    events.filter { $0.outcome == outcome }.reduce(0) { $0 + $1.quantity }
}

private struct MonthSummary: View {
    let events: [ConsumptionEvent]

    var body: some View {
        let current = yearMonth(Dates.today)
        let month = events.filter { yearMonth($0.epochDay) == current }
        let eaten = total(month, .eaten)
        let wasted = total(month, .wasted)
        let all = eaten + wasted
        let saved = all > 0 ? Double(eaten) / Double(all) : 0
        VStack(alignment: .leading, spacing: 10) {
            Text(monthName(current, short: false)).font(.headline)
            if all == 0 {
                Text("Questo mese ancora niente: si comincia!")
            } else {
                Text("\(Int(saved * 100))% salvato").font(.largeTitle.bold())
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.red.opacity(0.6))
                        Capsule().fill(Palette.primary).frame(width: geo.size.width * saved)
                    }
                }
                .frame(height: 10)
                Text("🍽️ \(eaten) mangiati · 🗑️ \(wasted) buttati")
                Text(saved >= 0.9 ? "Bravissimi, quasi zero sprechi! 🌱"
                     : saved >= 0.7 ? "Ottimo lavoro, continuate così."
                     : saved >= 0.5 ? "Si può fare di meglio: date un'occhiata a ciò che scade prima di cucinare."
                     : "Tanti sprechi questo mese: prova ad attivare il riepilogo quotidiano.")
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Palette.secondaryContainer, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct MonthBar: Identifiable {
    let month: String
    let kind: String
    let count: Int
    var id: String { month + kind }
}

private struct MonthsChart: View {
    let events: [ConsumptionEvent]

    var body: some View {
        let current = yearMonth(Dates.today)
        let bars: [MonthBar] = (0..<6).reversed().flatMap { back -> [MonthBar] in
            let ym = current - back
            let inMonth = events.filter { yearMonth($0.epochDay) == ym }
            let name = monthName(ym, short: true)
            return [
                MonthBar(month: name, kind: "Mangiati", count: total(inMonth, .eaten)),
                MonthBar(month: name, kind: "Buttati", count: total(inMonth, .wasted)),
            ]
        }
        VStack(alignment: .leading, spacing: 12) {
            Text("Ultimi sei mesi").font(.headline)
            Chart(bars) { bar in
                BarMark(x: .value("Mese", bar.month), y: .value("Prodotti", bar.count))
                    .foregroundStyle(by: .value("Esito", bar.kind))
            }
            .chartForegroundStyleScale(["Mangiati": Palette.primary, "Buttati": Color.red])
            .frame(height: 180)
        }
        .padding(16)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct TopEntry: Identifiable {
    let key: String
    let name: String
    let count: Int
    var id: String { key }
}

private struct TopList: View {
    let title: String
    let events: [ConsumptionEvent]
    let color: Color

    var body: some View {
        if !events.isEmpty {
            let top: [TopEntry] = Dictionary(grouping: events) { catalogKey($0.name) }
                .map { key, list in TopEntry(key: key, name: list[0].name, count: list.reduce(0) { $0 + $1.quantity }) }
                .sorted { $0.count > $1.count }
                .prefix(5)
                .map { $0 }
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                ForEach(top) { item in
                    HStack {
                        Text(Emoji.forName(item.name))
                        Text(item.name)
                        Spacer()
                        Text("×\(item.count)").bold().foregroundStyle(color)
                    }
                }
            }
            .padding(16)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}
