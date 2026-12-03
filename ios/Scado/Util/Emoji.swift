import Foundation

/// Un tocco di colore: indovina un'emoji dal nome del prodotto (come su Android).
enum Emoji {
    private static let table: [([String], String)] = [
        (["latte", "panna"], "🥛"),
        (["yogurt", "yogourt", "kefir"], "🥣"),
        (["uov"], "🥚"),
        (["formagg", "mozzarell", "parmigian", "grana", "ricotta", "stracchino", "gorgonzola",
          "pecorino", "burrata", "scamorza", "fontina", "provola", "mascarpone", "feta", "brie"], "🧀"),
        (["burro"], "🧈"),
        (["prosciutt", "salame", "mortadell", "speck", "bresaola", "pancetta", "coppa", "bacon"], "🥓"),
        (["wurstel", "würstel", "hot dog"], "🌭"),
        (["pollo", "tacchino"], "🍗"),
        (["carne", "manzo", "maiale", "vitello", "bistecc", "macinat", "salsicc", "hamburger"], "🥩"),
        (["pesce", "salmone", "tonno", "merluzzo", "orata", "branzino", "sgombro"], "🐟"),
        (["gamber", "scampi"], "🦐"),
        (["insalata", "lattuga", "rucola", "spinaci", "bietol", "cavol", "verza"], "🥬"),
        (["broccol"], "🥦"),
        (["pomodor", "pelati", "passata"], "🍅"),
        (["carot"], "🥕"),
        (["zucchin", "cetriol"], "🥒"),
        (["peperon"], "🫑"),
        (["melanzan"], "🍆"),
        (["patat"], "🥔"),
        (["cipoll"], "🧅"),
        (["aglio"], "🧄"),
        (["funghi", "fungo", "champignon"], "🍄"),
        (["avocado"], "🥑"),
        (["mais"], "🌽"),
        (["mela", "mele"], "🍎"),
        (["pera", "pere"], "🍐"),
        (["banan"], "🍌"),
        (["fragol"], "🍓"),
        (["uva"], "🍇"),
        (["limon"], "🍋"),
        (["arancia", "arance", "mandarin", "clementin"], "🍊"),
        (["pesca", "pesche", "albicocc"], "🍑"),
        (["ciliegi"], "🍒"),
        (["kiwi"], "🥝"),
        (["ananas"], "🍍"),
        (["anguria", "melone", "cocomero"], "🍉"),
        (["mirtill", "lampon", "frutti di bosco"], "🫐"),
        (["pane", "panino", "baguette", "focaccia", "piadin"], "🍞"),
        (["cornett", "brioche", "croissant"], "🥐"),
        (["pizza"], "🍕"),
        (["pasta", "spaghett", "tortellin", "ravioli", "gnocchi", "lasagn"], "🍝"),
        (["riso"], "🍚"),
        (["torta", "dolce", "tiramis"], "🍰"),
        (["cioccolat", "nutella"], "🍫"),
        (["gelato"], "🍦"),
        (["biscott"], "🍪"),
        (["succo", "spremut"], "🧃"),
        (["birra"], "🍺"),
        (["vino", "prosecco", "spumante"], "🍷"),
        (["acqua"], "💧"),
        (["hummus", "salsa", "sugo", "pesto", "maionese", "ketchup", "senape"], "🫙"),
        (["tofu", "seitan"], "🧆"),
    ]

    static func forName(_ name: String) -> String {
        let n = name.lowercased(with: Locale(identifier: "it_IT")).trimmed
        if n.isEmpty { return "🛒" }
        let words = n.components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
        for (keys, emoji) in table {
            for k in keys {
                // Le chiavi brevi devono essere quasi una parola intera,
                // così "mela" non scatta dentro "melanzane".
                let hit: Bool
                if k.count <= 4 {
                    hit = words.contains { $0 == k || ($0.hasPrefix(k) && $0.count <= k.count + 1) }
                } else {
                    hit = n.contains(k)
                }
                if hit { return emoji }
            }
        }
        return "🍽️"
    }

    private static let openedDays: [([String], Int)] = [
        (["mozzarell", "burrata", "ricotta", "stracchino", "panna", "pesce", "salmone", "carne", "macinat", "pollo"], 2),
        (["prosciutt", "mortadell", "bresaola", "affettat", "yogurt", "wurstel", "würstel", "insalata"], 3),
        (["latte", "sugo", "passata", "pelati", "pesto", "hummus"], 4),
        (["succo", "spremut"], 5),
        (["formagg", "parmigian", "grana", "pecorino", "burro", "salame", "speck"], 14),
        (["maionese", "ketchup", "senape", "marmellat", "confettur"], 30),
    ]

    /// Quanti giorni dura di solito una volta aperto (se non lo sappiamo già).
    static func openedDaysGuess(_ name: String) -> Int {
        let n = name.lowercased(with: Locale(identifier: "it_IT"))
        return openedDays.first { keys, _ in keys.contains { n.contains($0) } }?.1 ?? 3
    }
}
