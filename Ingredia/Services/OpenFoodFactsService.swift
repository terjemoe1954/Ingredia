import Foundation

struct OFFProductResponse: Decodable {
    let status: Int?
    let statusVerbose: String?
    let product: OFFProduct?

    enum CodingKeys: String, CodingKey {
        case status
        case statusVerbose = "status_verbose"
        case product
    }
}

struct OFFProduct: Decodable {
    let code: String?
    let productName: String?
    let brands: String?
    let ingredientsText: String?
    let allergensTags: [String]?
    let tracesTags: [String]?
    let categoriesTagsEN: [String]?
    let countriesTags: [String]?
    let imageFrontSmallURL: String?
    let lastModifiedTimestamp: Int?

    enum CodingKeys: String, CodingKey {
        case code
        case productName = "product_name"
        case brands
        case ingredientsText = "ingredients_text"
        case allergensTags = "allergens_tags"
        case tracesTags = "traces_tags"
        case categoriesTagsEN = "categories_tags_en"
        case countriesTags = "countries_tags"
        case imageFrontSmallURL = "image_front_small_url"
        case lastModifiedTimestamp = "last_modified_t"
    }
}

struct OFFSearchResponse: Decodable {
    let products: [OFFProduct]
    let count: Int?
}

enum ProductLookupError: LocalizedError {
    case invalidBarcode
    case productNotFound
    case badResponse
    case offline
    case timedOut
    case serverIssue
    case serviceUnavailable
    case dataSourceUnauthorized

    var errorDescription: String? {
        description(language: .current)
    }

    func description(language: AppLanguage) -> String {
        switch self {
        case .invalidBarcode:
            return AppText.text(.productLookupInvalidBarcode, language: language)
        case .productNotFound:
            return AppText.text(.productLookupNotFound, language: language)
        case .badResponse:
            return AppText.text(.productLookupBadResponse, language: language)
        case .offline:
            return AppText.text(.productLookupOffline, language: language)
        case .timedOut:
            return AppText.text(.productLookupTimedOut, language: language)
        case .serverIssue, .serviceUnavailable:
            return AppText.text(.productLookupServerIssue, language: language)
        case .dataSourceUnauthorized:
            return AppText.text(.productLookupDataSourceUnauthorized, language: language)
        }
    }
}

@MainActor
final class OpenFoodFactsService: ProductDataProvider {
    static let shared = OpenFoodFactsService()
    let providerID = "open_food_facts"
    let displayName = "Open Food Facts"
    let isEnabled = true
    let supportsAlternativeSearch = true
    let sourceTrustLevel = ProductSourceTrustLevel.community

    func fetchProduct(barcode: String) async throws -> ScannedProduct {
        guard let record = try await fetchProductRecord(barcode: barcode) else {
            throw ProductLookupError.productNotFound
        }

        return record.asScannedProduct()
    }

    func fetchAlternativeCandidates(
        categoryNames: [String],
        excludingBarcode barcode: String,
        limitPerCategory: Int = 12,
        maxResults: Int = 36
    ) async throws -> [ScannedProduct] {
        let records = try await fetchAlternativeCandidateRecords(
            categoryNames: categoryNames,
            excludingBarcode: barcode,
            limitPerCategory: limitPerCategory,
            maxResults: maxResults
        )
        return records.map { $0.asScannedProduct() }
    }

    func fetchProductRecord(barcode: String) async throws -> ProviderProductRecord? {
        let clean = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty,
              clean.allSatisfy({ $0.isNumber }) else {
            throw ProductLookupError.invalidBarcode
        }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "world.openfoodfacts.org"
        components.path = "/api/v2/product/\(clean)"
        components.queryItems = [
            URLQueryItem(
                name: "fields",
                value: "code,product_name,brands,ingredients_text,allergens_tags,traces_tags,categories_tags_en,image_front_small_url,last_modified_t"
            )
        ]

        let decoded: OFFProductResponse = try await Self.fetch(url: components.url)

        guard decoded.status == 1, let product = decoded.product else {
            throw ProductLookupError.productNotFound
        }

        return Self.makeRecord(from: product, fallbackBarcode: clean, providerID: providerID)
    }

    func fetchAlternativeCandidateRecords(
        categoryNames: [String],
        excludingBarcode barcode: String,
        limitPerCategory: Int,
        maxResults: Int
    ) async throws -> [ProviderProductRecord] {
        try await fetchAlternativeCandidateRecords(
            categoryNames: categoryNames,
            excludingBarcode: barcode,
            limitPerCategory: limitPerCategory,
            maxResults: maxResults,
            needsMoreCandidates: { Self.shouldFetchAdditionalPage(from: $0) }
        )
    }

    func fetchAlternativeCandidateRecords(
        categoryNames: [String],
        excludingBarcode barcode: String,
        limitPerCategory: Int,
        maxResults: Int,
        needsMoreCandidates: ([ProviderProductRecord]) -> Bool
    ) async throws -> [ProviderProductRecord] {
        try await searchAlternativeCandidates(
            categoryNames: categoryNames,
            excludingBarcode: barcode,
            limitPerCategory: limitPerCategory,
            maxResults: maxResults,
            needsMoreCandidates: needsMoreCandidates
        )
    }

    func fetchNorwegianAlternativeCandidates(
        categoryNames: [String],
        excludingBarcode barcode: String,
        onUnavailable: () -> Void = {},
        needsMoreCandidates: ([ProviderProductRecord]) -> Bool
    ) async throws -> [ScannedProduct] {
        try await searchAlternativeCandidates(
            categoryNames: categoryNames,
            excludingBarcode: barcode,
            limitPerCategory: 12,
            maxResults: 48,
            country: "en:norway",
            onUnavailable: onUnavailable,
            needsMoreCandidates: needsMoreCandidates
        ).map { $0.asScannedProduct() }
    }

    private func searchAlternativeCandidates(
        categoryNames: [String],
        excludingBarcode barcode: String,
        limitPerCategory: Int,
        maxResults: Int,
        country: String? = nil,
        onUnavailable: () -> Void = {},
        needsMoreCandidates: ([ProviderProductRecord]) -> Bool
    ) async throws -> [ProviderProductRecord] {
        let cleanCategories = Self.normalizedCategories(categoryNames)

        guard !cleanCategories.isEmpty, maxResults > 0 else {
            return []
        }

        var seenBarcodes = Set<String>()
        var results: [ProviderProductRecord] = []
        var lastError: Error?

        for categoryName in cleanCategories {
            for page in 1...2 {
                try Task.checkCancellation()
                do {
                    let records = try await fetchAlternativeCandidatesPage(
                        categoryName: categoryName,
                        excludingBarcode: barcode,
                        page: page,
                        limit: limitPerCategory,
                        country: country
                    )
                    results.append(contentsOf: records.products.filter { seenBarcodes.insert($0.barcode).inserted })
                    if results.count >= maxResults {
                        return Array(results.prefix(maxResults))
                    }
                    guard needsMoreCandidates(results) else {
                        return results
                    }
                    // A short page can still contain filtered-out records. Use the API's page metadata.
                    guard records.hasNextPage else { break }
                } catch {
                    try Task.checkCancellation()
                    if case ProductLookupError.serviceUnavailable = error { onUnavailable() }
                    lastError = error
                    break
                }
            }
        }

        if results.isEmpty, let lastError {
            throw lastError
        }

        return results
    }

    static func normalizedTags(_ tags: [String]) -> [String] {
        ProductTagFormatting.normalizedTags(tags)
    }

    static func normalizedCategories(_ categories: [String]) -> [String] {
        ProductCategoryMatching.uniqueLabels(categories)
    }

    private func fetchAlternativeCandidatesPage(
        categoryName: String,
        excludingBarcode barcode: String,
        page: Int,
        limit: Int,
        country: String?
    ) async throws -> (products: [ProviderProductRecord], hasNextPage: Bool) {
        var queryItems = [
            URLQueryItem(name: "categories_tags_en", value: categoryName),
            URLQueryItem(name: "sort_by", value: "popularity_key"),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(limit))
        ]
        if let country {
            queryItems.append(URLQueryItem(name: "countries_tags", value: country))
        }
        return try await fetchAlternativeCandidates(
            queryItems: queryItems,
            excludingBarcode: barcode,
            page: page,
            limit: limit,
            requiredCountry: country
        )
    }

    static func shouldFetchAdditionalPage(
        from records: [ProviderProductRecord],
        minimumUsableCandidates: Int = 4
    ) -> Bool {
        let usableCount = records.filter { record in
            let hasIngredients = ProductDataCompleteness.hasText(record.ingredientsText)
            let hasAllergenData = !ProductTagFormatting.normalizedTags(record.allergens).isEmpty
                || !ProductTagFormatting.normalizedTags(record.traces).isEmpty
            let hasCategoryData = !ProductCategoryMatching.uniqueLabels(record.categoryLabels).isEmpty
            return [hasIngredients, hasAllergenData, hasCategoryData].filter { $0 }.count >= 2
        }.count

        return usableCount < minimumUsableCandidates
    }

    private func fetchAlternativeCandidates(
        queryItems: [URLQueryItem],
        excludingBarcode barcode: String,
        page: Int,
        limit: Int,
        requiredCountry: String?
    ) async throws -> (products: [ProviderProductRecord], hasNextPage: Bool) {
        let excludedBarcode = Self.normalizedBarcode(barcode)
        var components = URLComponents()
        components.scheme = "https"
        components.host = "world.openfoodfacts.org"
        components.path = "/api/v2/search"
        let countryField = requiredCountry == nil ? "" : ",countries_tags"
        components.queryItems = queryItems + [
            URLQueryItem(
                name: "fields",
                value: "code,product_name,brands,ingredients_text,allergens_tags,traces_tags,categories_tags_en,image_front_small_url,last_modified_t\(countryField)"
            )
        ]

        let decoded: OFFSearchResponse = try await Self.fetch(url: components.url)
        let products = decoded.products.compactMap { product -> ProviderProductRecord? in
            guard let barcode = Self.validSearchBarcode(product.code),
                  barcode != excludedBarcode else {
                return nil
            }

            if let requiredCountry, product.countriesTags?.contains(requiredCountry) != true {
                return nil
            }

            return Self.makeRecord(
                from: product,
                fallbackBarcode: barcode,
                providerID: providerID
            )
        }
        let hasNextPage = decoded.count.map { $0 > page * limit } ?? (decoded.products.count >= limit)
        return (products, hasNextPage)
    }

    private static func fetch<Response: Decodable>(url: URL?) async throws -> Response {
        guard let url else {
            throw ProductLookupError.badResponse
        }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(AppMetadata.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw mapRequestError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw ProductLookupError.badResponse
        }

        guard 200..<300 ~= http.statusCode else {
            throw mapHTTPStatus(http.statusCode)
        }

        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw ProductLookupError.badResponse
        }
    }

    private static func makeRecord(
        from product: OFFProduct,
        fallbackBarcode: String? = nil,
        providerID: String
    ) -> ProviderProductRecord {
        ProviderProductRecord(
            providerID: providerID,
            providerName: OpenFoodFactsService.shared.displayName,
            sourceTrustLevel: OpenFoodFactsService.shared.sourceTrustLevel,
            barcode: normalizedBarcode(product.code, fallback: fallbackBarcode),
            name: normalizedProductName(product.productName),
            brands: normalizedText(product.brands),
            ingredientsText: normalizedText(product.ingredientsText),
            allergens: normalizedTags(product.allergensTags ?? []),
            traces: normalizedTags(product.tracesTags ?? []),
            categoryLabels: normalizedCategories(product.categoriesTagsEN ?? []),
            imageURLString: normalizedImageURLString(product.imageFrontSmallURL),
            lastModifiedAt: date(fromUnixTimestamp: product.lastModifiedTimestamp)
        )
    }

    static func normalizedBarcode(_ barcode: String?, fallback: String? = nil) -> String {
        ProductDataCompleteness.normalizedText(barcode)
        ?? ProductDataCompleteness.normalizedText(fallback)
        ?? ""
    }

    static func validSearchBarcode(_ barcode: String?) -> String? {
        guard let normalized = ProductDataCompleteness.normalizedText(barcode),
              normalized.allSatisfy(\.isNumber) else {
            return nil
        }

        return normalized
    }

    static func normalizedOptionalText(_ value: String?) -> String? {
        ProductDataCompleteness.normalizedText(value)
    }

    static func normalizedImageURLString(_ value: String?) -> String? {
        ProductDataCompleteness.normalizedHTTPURLString(value)
    }

    static func normalizedProductName(_ name: String?) -> String {
        ProductDataCompleteness.normalizedText(name) ?? AppText.text(.unknownProduct)
    }

    static func normalizedText(_ value: String?) -> String {
        ProductDataCompleteness.normalizedText(value) ?? ""
    }

    static func date(fromUnixTimestamp timestamp: Int?) -> Date? {
        guard let timestamp, timestamp >= 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(timestamp))
    }

    static func mapRequestError(_ error: Error) -> ProductLookupError {
        guard let urlError = error as? URLError else {
            return .badResponse
        }

        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return .offline
        case .timedOut:
            return .timedOut
        case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .secureConnectionFailed, .cannotLoadFromNetwork:
            return .serverIssue
        default:
            return .badResponse
        }
    }

    static func mapHTTPStatus(_ statusCode: Int) -> ProductLookupError {
        switch statusCode {
        case 404:
            return .productNotFound
        case 408:
            return .timedOut
        case 503:
            return .serviceUnavailable
        case 429, 500...599:
            return .serverIssue
        default:
            return .badResponse
        }
    }
}
