import Foundation

/// Trova la data di scadenza in un testo letto dalla fotocamera.
/// Stesse regole dell'app Android.
enum DateReader {
    private static let months: [String: Int] = [
        "gen": 1, "jan": 1, "feb": 2, "mar": 3, "apr": 4, "mag": 5, "may": 5,
        "giu": 6, "jun": 6, "lug": 7, "jul": 7, "ago": 8, "aug": 8, "set": 9,
        "sep": 9, "ott": 10, "oct": 10, "nov": 11, "dic": 12, "dec": 12,
    ]

    // 31/12/2025, 31.12.25, 31-12-2025, 31 12 25
    private static let dmy = regex(#"(?<!\d)(\d{1,2})\s?[./\-\s]\s?(\d{1,2})\s?[./\-\s]\s?(\d{4}|\d{2})(?!\d)"#)
    // 31 DIC 2025, 31DIC25
    private static let dMonY = regex(#"(?<!\d)(\d{1,2})\s?[./\-]?\s?([A-Za-z]{3})[A-Za-z]*\.?\s?[./\-]?\s?(\d{4}|\d{2})(?!\d)"#)
    // 12/2025 (fine mese)
    private static let my = regex(#"(?<![\d./\-])(\d{1,2})\s?[./\-]\s?(\d{4})(?!\d)"#)
    // 31/12 senza anno
    private static let dm = regex(#"(?<![\d./\-])(\d{1,2})\s?[./\-]\s?(\d{1,2})(?![\d./\-])"#)

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }

    private static func groups(_ re: NSRegularExpression, in text: String) -> [[String]] {
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (1..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    private static func day(_ d: Int, _ m: Int, _ y: Int) -> Int? {
        guard (1...12).contains(m), (1...31).contains(d) else { return nil }
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d
        guard let date = Dates.local.date(from: c),
              Dates.local.component(.day, from: date) == d else { return nil }
        return Dates.epochDay(of: date)
    }

    private static func year(_ s: String) -> Int {
        let y = Int(s) ?? 0
        return s.count == 2 ? 2000 + y : y
    }

    /// Tra le date trovate sceglie la più vicina nel futuro (o di poco passata).
    static func findDate(in text: String) -> Int? {
        let today = Dates.today
        var found: [Int] = []

        for g in groups(dmy, in: text) {
            if let d = day(Int(g[0]) ?? 0, Int(g[1]) ?? 0, year(g[2])) { found.append(d) }
        }
        for g in groups(dMonY, in: text) {
            if let m = months[String(g[1].lowercased().prefix(3))],
               let d = day(Int(g[0]) ?? 0, m, year(g[2])) { found.append(d) }
        }
        if found.isEmpty {
            for g in groups(my, in: text) {
                let m = Int(g[0]) ?? 0, y = Int(g[1]) ?? 0
                guard (1...12).contains(m) else { continue }
                // ultimo giorno del mese = primo del mese dopo - 1
                let next = m == 12 ? day(1, 1, y + 1) : day(1, m + 1, y)
                if let next { found.append(next - 1) }
            }
        }
        if found.isEmpty {
            let currentYear = Dates.components(epochDay: today).year ?? 2026
            for g in groups(dm, in: text) {
                guard let d = day(Int(g[0]) ?? 0, Int(g[1]) ?? 0, currentYear) else { continue }
                found.append(d < today - 7 ? (day(Int(g[0]) ?? 0, Int(g[1]) ?? 0, currentYear + 1) ?? d) : d)
            }
        }
        return found.filter { $0 >= today - 7 && $0 < today + 6 * 366 }.min()
    }
}
