#if DEBUG
import Foundation

@MainActor
struct KassalappAlternativeService {
    private struct Response: Decodable {
        let data: [Product]
    }

    private struct Product: Decodable {
        struct Category: Decodable { let name: String }
        struct Allergen: Decodable {
            let code: String
            let contains: String?
        }

        let ean: String?
        let name: String
        let brand: String?
        let ingredients: String?
        let image: String?
        let category: [Category]?
        let allergens: [Allergen]?

        func candidate(for profile: UserProfile, excluding sourceBarcode: String) -> ScannedProduct? {
            guard let barcode = OpenFoodFactsService.validSearchBarcode(ean), barcode != sourceBarcode else { return nil }
            let attributes = (allergens ?? []).compactMap { item -> (String, String)? in
                guard let id = KassalappAlternativeService.allergenIDs[item.code.lowercased()] else { return nil }
                return (id, item.contains ?? "UNKNOWN")
            }
            let statuses = Dictionary(grouping: attributes, by: { $0.0 })
            guard profile.allergenIDs.allSatisfy({ id in
                guard let entries = statuses[id] else { return false }
                return entries.allSatisfy { ["YES", "NO", "MAY_CONTAIN"].contains($0.1) }
            }) else { return nil }

            let declaredAbsent = statuses.compactMap { id, entries in
                let coversGroup = id != "nuts" || (allergens ?? []).contains {
                    $0.code.lowercased() == "notter" && $0.contains == "NO"
                }
                return coversGroup && entries.allSatisfy { $0.1 == "NO" } ? id : nil
            }.sorted()

            return ProviderProductRecord(
                providerID: "kassalapp", providerName: "Kassalapp", sourceTrustLevel: .limited,
                barcode: barcode, name: name, brands: brand ?? "", ingredientsText: ingredients ?? "",
                allergens: attributes.filter { $0.1 == "YES" }.map { $0.0 },
                traces: attributes.filter { $0.1 == "MAY_CONTAIN" }.map { $0.0 },
                declaredAbsentAllergens: declaredAbsent,
                categoryLabels: (category ?? []).map(\.name), imageURLString: image, lastModifiedAt: nil
            ).asScannedProduct()
        }
    }

    private static let allergenIDs = [
        "melk": "milk", "notter": "nuts", "peanotter": "peanuts", "gluten": "gluten",
        "egg": "eggs", "soya": "soybeans", "sesam": "sesame-seeds", "fisk": "fish",
        "skalldyr": "crustaceans", "selleri": "celery", "sennep": "mustard",
        "lupiner": "lupin", "blotdyr": "molluscs", "sulfitt": "sulphur-dioxide-and-sulphites",
        "hasselnotter": "nuts", "cashewnotter": "nuts", "mandler": "nuts", "valnotter": "nuts",
        "paranotter": "nuts", "pekannotter": "nuts", "pistasjnotter": "nuts", "macademiannotter": "nuts"
    ]

    let apiKey: String
    var transport: (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    static var configured: Self? {
        let keychainKey = try? KassalappAPIKeyStore.read()
        let environmentKey = ProcessInfo.processInfo.environment["KASSALAPP_API_KEY"]
        if let key = ProductDataCompleteness.normalizedText(keychainKey ?? environmentKey) {
            return Self(apiKey: key)
        }
        return nil
    }

    func candidates(for search: NorwegianSubstituteSearch, source: ScannedProduct, profile: UserProfile) async throws -> [ScannedProduct] {
        var candidates: [ScannedProduct] = []
        var lastError: Error?
        for term in search.kassalappQueries {
            do {
                var url = URLComponents()
                url.scheme = "https"
                url.host = "kassal.app"
                url.path = "/api/v1/products"
                url.queryItems = [
                    URLQueryItem(name: "search", value: term),
                    URLQueryItem(name: "size", value: "12"),
                    URLQueryItem(name: "exclude_without_ean", value: "1")
                ]
                guard let endpoint = url.url else { throw ProductLookupError.badResponse }
                var request = URLRequest(url: endpoint, timeoutInterval: 10)
                request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                let (data, response) = try await transport(request)
                guard let http = response as? HTTPURLResponse else { throw ProductLookupError.badResponse }
                guard (200..<300).contains(http.statusCode) else {
                    if http.statusCode == 401 || http.statusCode == 403 { throw ProductLookupError.dataSourceUnauthorized }
                    throw OpenFoodFactsService.mapHTTPStatus(http.statusCode)
                }
                let decoded = try JSONDecoder().decode(Response.self, from: data)
                candidates += decoded.data.compactMap { $0.candidate(for: profile, excluding: source.barcode) }
                    .filter(search.matches)
            } catch {
                try Task.checkCancellation()
                if case ProductLookupError.dataSourceUnauthorized = error { throw error }
                lastError = error
            }
        }
        if candidates.isEmpty, let lastError { throw lastError }
        return candidates
    }
}
#endif
