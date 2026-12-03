import Foundation

enum BarcodeLookup {
    /// Il nome del prodotto secondo Open Food Facts (database libero e gratuito).
    static func productName(_ barcode: String) async -> String? {
        guard !barcode.isEmpty, barcode.allSatisfy(\.isNumber),
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json" +
                            "?fields=product_name_it,product_name,generic_name_it,brands") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Scado/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        guard let result = try? await URLSession.shared.data(for: request),
              (result.1 as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any],
              (json["status"] as? NSNumber)?.intValue == 1,
              let product = json["product"] as? [String: Any] else { return nil }
        let name = ["product_name_it", "product_name", "generic_name_it"]
            .compactMap { (product[$0] as? String)?.trimmed }
            .first { !$0.isEmpty }
        guard let name else { return nil }
        let brand = ((product["brands"] as? String) ?? "").split(separator: ",").first.map { String($0).trimmed } ?? ""
        let full = !brand.isEmpty && !name.localizedCaseInsensitiveContains(brand) ? "\(name) \(brand)" : name
        return String(full.prefix(100))
    }
}
