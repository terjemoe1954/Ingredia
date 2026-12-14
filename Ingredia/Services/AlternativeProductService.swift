import Foundation

enum ProductDataQuality {
    case highConfidence
    case limitedInformation
    case unknown

    var title: String {
        title(language: .current)
    }

    func title(language: AppLanguage) -> String {
        switch self {
        case .highConfidence:
            return AppText.text(.dataQualityHigh, language: language)
        case .limitedInformation:
            return AppText.text(.dataQualityLimited, language: language)
        case .unknown:
            return AppText.text(.dataQualityUnknown, language: language)
        }
    }

    var detail: String {
        detail(language: .current)
    }

    func detail(language: AppLanguage) -> String {
        switch self {
        case .highConfidence:
            return AppText.text(.dataQualityHighDetail, language: language)
        case .limitedInformation:
            return AppText.text(.dataQualityLimitedDetail, language: language)
        case .unknown:
            return AppText.text(.dataQualityUnknownDetail, language: language)
        }
    }
}

extension ProductSourceTrustLevel {
    func title(language: AppLanguage = .current) -> String {
        switch self {
        case .community:
            return AppText.text(.sourceTrustCommunity, language: language)
        case .verified:
            return AppText.text(.sourceTrustVerified, language: language)
        case .limited:
            return AppText.text(.sourceTrustLimited, language: language)
        }
    }

    func detail(language: AppLanguage = .current) -> String {
        switch self {
        case .community:
            return AppText.text(.sourceTrustCommunityDetail, language: language)
        case .verified:
            return AppText.text(.sourceTrustVerifiedDetail, language: language)
        case .limited:
            return AppText.text(.sourceTrustLimitedDetail, language: language)
        }
    }
}

struct ProductSafetyAssessment {
    let result: SafetyResult
    let dataQuality: ProductDataQuality
    let completenessScore: Int
}

struct AlternativeProduct: Identifiable {
    let product: ScannedProduct
    let assessment: ProductSafetyAssessment
    let categoryMatchDepth: Int
    let isFromHistory: Bool
    let recommendationReasons: [AppTextKey]

    var id: String { product.barcode }
}

enum AlternativeLookupOutcome {
    case noProfile
    case sourceProductCompatible
    case insufficientCategoryData
    case noCandidateProducts
    case noMatches
    case cachedResults([AlternativeProduct])
    case results([AlternativeProduct])

    var message: String {
        message(language: .current)
    }

    func message(language: AppLanguage) -> String {
        switch self {
        case .noProfile:
            return AppText.text(.alternativeNeedsProfile, language: language)
        case .sourceProductCompatible:
            return AppText.text(.alternativeOnlyForConflicts, language: language)
        case .insufficientCategoryData:
            return AppText.text(.alternativeMissingCategoryData, language: language)
        case .noCandidateProducts:
            return AppText.text(.alternativeNoCandidateProducts, language: language)
        case .noMatches:
            return AppText.text(.alternativeNoMatches, language: language)
        case .cachedResults:
            return AppText.text(.alternativeCachedResults, language: language)
        case .results:
            return ""
        }
    }
}

@MainActor
final class AlternativeProductService {
    static let shared = AlternativeProductService()

    typealias NorwegianPrimary = (NorwegianSubstituteSearch, ScannedProduct, UserProfile, AppLanguage, () -> Void) async throws -> [ScannedProduct]

    private static let defaultPrimary: NorwegianPrimary = { search, source, profile, language, onUnavailable in
        try await AlternativeProductService.norwegianCandidates(
            categories: search.categories, source: source, profile: profile,
            language: language, onUnavailable: onUnavailable, matches: search.matches
        )
    }

    #if DEBUG
    private let primary: NorwegianPrimary
    private let kassalapp: KassalappAlternativeService?

    init(primary: NorwegianPrimary? = nil, kassalapp: KassalappAlternativeService? = nil) {
        self.primary = primary ?? Self.defaultPrimary
        self.kassalapp = kassalapp
    }
    #else
    private let primary = defaultPrimary
    #endif

    func alternatives(
        for product: ScannedProduct,
        profile: UserProfile?,
        cachedProducts: [ScannedProduct] = [],
        cachedAlternatives: [ScannedProduct] = [],
        language: AppLanguage? = nil
    ) async throws -> AlternativeLookupOutcome {
        let language = language ?? .current

        guard let profile else {
            return .noProfile
        }

        let sourceAssessment = AlternativeRankingService.assessment(for: product, profile: profile, language: language)
        guard !profile.allergenIDs.isEmpty, sourceAssessment.result.level != .compatible else {
            return .sourceProductCompatible
        }

        let categoryNames = Self.categoryCandidates(for: product)
        let norwegianSearch = NorwegianSubstituteSearch(source: product, profile: profile)
        let inferredType = categoryNames.isEmpty ? NorwegianProductType.inferred(from: product.name) : nil
        if categoryNames.isEmpty && inferredType == nil && norwegianSearch == nil && cachedAlternatives.isEmpty {
            return .insufficientCategoryData
        }

        var remoteCandidates: [ScannedProduct] = []
        var remoteError: Error?
        #if DEBUG
        var primaryUnavailable = false
        #endif
        do {
            if let norwegianSearch {
                #if DEBUG
                if UserDefaults.standard.bool(forKey: KassalappAPIKeyStore.simulateUnavailableKey),
                   KassalappAlternativeService.configured != nil {
                    throw ProductLookupError.serviceUnavailable
                }
                remoteCandidates = try await primary(norwegianSearch, product, profile, language) {
                    primaryUnavailable = true
                }
                #else
                remoteCandidates = try await primary(norwegianSearch, product, profile, language) {}
                #endif
            } else if !categoryNames.isEmpty {
                remoteCandidates = try await ProductLookupAggregator.shared.fetchAlternativeCandidates(
                    categoryNames: categoryNames,
                    excludingBarcode: product.barcode,
                    maxResults: categoryNames.count * 24,
                    needsMoreCandidates: { records in
                        Self.needsMoreCandidates(records, source: product, profile: profile, language: language)
                    }
                )
            } else if let inferredType {
                remoteCandidates = try await Self.norwegianCandidates(
                    categories: inferredType.searchCategories(for: profile), source: product, profile: profile,
                    language: language, matches: { inferredType.matches($0, profile: profile) }
                )
            }
        } catch {
            try Task.checkCancellation()
            #if DEBUG
            if case ProductLookupError.serviceUnavailable = error { primaryUnavailable = true }
            #endif
            remoteError = error
        }

        #if DEBUG
        if primaryUnavailable,
           let norwegianSearch,
           let reserve = kassalapp ?? KassalappAlternativeService.configured,
           Self.needsMoreCompatibleCandidates(remoteCandidates, profile: profile, language: language) {
            do {
                let backup = try await reserve.candidates(for: norwegianSearch, source: product, profile: profile)
                let candidatesByBarcode = Dictionary(grouping: remoteCandidates + backup, by: \.barcode)
                let conflicts = Set(candidatesByBarcode.compactMap { barcode, candidates in
                    candidates.contains {
                        SafetyAnalyzer.analyze(product: $0, profile: profile, language: language).level == .avoid
                    } ? barcode : nil
                })
                remoteCandidates = (remoteCandidates + backup).filter { !conflicts.contains($0.barcode) }
            } catch {
                try Task.checkCancellation()
                if remoteCandidates.isEmpty { remoteError = error }
            }
        }

        #endif

        let localCandidates: [ScannedProduct]
        if norwegianSearch != nil {
            // Older cached alternatives may come from an unrestricted market search.
            localCandidates = []
        } else if let inferredType {
            localCandidates = cachedAlternatives.filter { inferredType.matches($0, profile: profile) }
        } else {
            localCandidates = categoryNames.isEmpty ? cachedAlternatives : cachedAlternatives + cachedProducts
        }
        let candidates = Self.mergedCandidates(
            localCandidates: localCandidates,
            remoteCandidates: remoteCandidates,
            comparedTo: product
        )
        let sourceBarcode = ProductDataCompleteness.normalizedText(product.barcode) ?? product.barcode
        let localBarcodes = Set(
            cachedProducts
                .compactMap { cachedProduct -> String? in
                    let barcode = ProductDataCompleteness.normalizedText(cachedProduct.barcode) ?? cachedProduct.barcode
                    return barcode == sourceBarcode ? nil : barcode
                }
        )
        let relevantCandidates = categoryNames.isEmpty || norwegianSearch != nil ? candidates : candidates.filter {
            ProductCategoryMatching.hasOverlap($0.categoryLabels, categoryNames)
        }
        let filteredCandidates = Self.filteredCandidates(relevantCandidates, for: profile)

        let ranked = AlternativeRankingService.rank(
            candidates: filteredCandidates,
            comparedTo: product,
            profile: profile,
            localBarcodes: localBarcodes,
            language: language
        )

        guard !ranked.isEmpty else {
            if let remoteError {
                throw remoteError
            }

            return candidates.isEmpty ? .noCandidateProducts : .noMatches
        }

        let visibleResults = Array(ranked.prefix(3))
        if remoteCandidates.isEmpty {
            return .cachedResults(visibleResults)
        }

        return .results(visibleResults)
    }

    private static func norwegianCandidates(
        categories: [String],
        source: ScannedProduct,
        profile: UserProfile,
        language: AppLanguage,
        onUnavailable: () -> Void = {},
        matches: (ScannedProduct) -> Bool
    ) async throws -> [ScannedProduct] {
        try await OpenFoodFactsService.shared.fetchNorwegianAlternativeCandidates(
            categoryNames: categories,
            excludingBarcode: source.barcode,
            onUnavailable: onUnavailable,
            needsMoreCandidates: { records in
                let relevant = records.map { $0.asScannedProduct() }.filter(matches)
                return needsMoreCompatibleCandidates(relevant, profile: profile, language: language)
            }
        ).filter(matches)
    }

    nonisolated static func categoryCandidates(for product: ScannedProduct) -> [String] {
        Array(ProductCategoryMatching.uniqueLabels(product.categoryLabels).suffix(3).reversed())
    }

    static func needsMoreCandidates(
        _ records: [ProviderProductRecord],
        source: ScannedProduct,
        profile: UserProfile,
        language: AppLanguage
    ) -> Bool {
        let relevantCategories = categoryCandidates(for: source)
        let candidates = records.map { $0.asScannedProduct() }.filter {
            ProductCategoryMatching.hasOverlap($0.categoryLabels, relevantCategories)
        }
        return needsMoreCompatibleCandidates(candidates, profile: profile, language: language)
    }

    private static func needsMoreCompatibleCandidates(
        _ candidates: [ScannedProduct],
        profile: UserProfile,
        language: AppLanguage
    ) -> Bool {
        filteredCandidates(candidates, for: profile).lazy.filter {
            AlternativeRankingService.assessment(for: $0, profile: profile, language: language).result.level == .compatible
        }.prefix(3).count < 3
    }

    static func filteredCandidates(_ candidates: [ScannedProduct], for profile: UserProfile) -> [ScannedProduct] {
        candidates.filter { candidate in
            AlternativeRankingService.completenessScore(for: candidate) >= 2
        }
    }

    static func mergedCandidates(
        localCandidates: [ScannedProduct],
        remoteCandidates: [ScannedProduct],
        comparedTo sourceProduct: ScannedProduct
    ) -> [ScannedProduct] {
        let sourceBarcode = ProductDataCompleteness.normalizedText(sourceProduct.barcode) ?? sourceProduct.barcode
        let sourceCategories = ProductCategoryMatching.uniqueLabels(sourceProduct.categoryLabels)
        let relevantLocalCandidates = localCandidates.filter { candidate in
            let candidateBarcode = ProductDataCompleteness.normalizedText(candidate.barcode) ?? candidate.barcode
            guard candidateBarcode != sourceBarcode else { return false }

            if sourceCategories.isEmpty {
                return AlternativeRankingService.completenessScore(for: candidate) >= 2
            }

            return ProductCategoryMatching.hasOverlap(candidate.categoryLabels, sourceCategories)
        }

        var mergedByBarcode: [String: ScannedProduct] = [:]
        var orderedBarcodes: [String] = []

        for candidate in remoteCandidates + relevantLocalCandidates {
            let candidateBarcode = ProductDataCompleteness.normalizedText(candidate.barcode) ?? candidate.barcode
            guard candidateBarcode != sourceBarcode else { continue }

            guard let existing = mergedByBarcode[candidateBarcode] else {
                mergedByBarcode[candidateBarcode] = candidate
                orderedBarcodes.append(candidateBarcode)
                continue
            }

            if AlternativeRankingService.preferredProduct(between: existing, and: candidate) == candidate {
                mergedByBarcode[candidateBarcode] = candidate
            }
        }

        return orderedBarcodes.compactMap { mergedByBarcode[$0] }
    }
}

enum NorwegianSubstituteSearch {
    case plantDrinks
    case chocolateSpreads
    case darkChocolate

    init?(source: ScannedProduct, profile: UserProfile) {
        let categories = source.categoryLabels
        let words = Set(source.name.lowercased().split { !$0.isLetter }.map(String.init))
        let avoidsMilk = profile.allergenIDs.contains("milk")
        let avoidsNuts = !Set(profile.allergenIDs).isDisjoint(with: ["nuts", "peanuts"])

        if avoidsMilk && (ProductCategoryMatching.hasOverlap(categories, ["Milks", "Semi-skimmed milks"])
                          || !words.isDisjoint(with: ["lettmelk", "helmelk", "skummetmelk"])) {
            self = .plantDrinks
        } else if avoidsNuts && (ProductCategoryMatching.hasOverlap(categories, ["Chocolate spreads", "Cocoa and hazelnuts spreads"])
                                 || !words.isDisjoint(with: ["nugatti", "sjokoladepålegg"])) {
            self = .chocolateSpreads
        } else if avoidsMilk && (ProductCategoryMatching.hasOverlap(categories, ["Milk chocolates"])
                                 || words.contains("melkesjokolade")) {
            self = .darkChocolate
        } else {
            return nil
        }
    }

    var categories: [String] {
        switch self {
        case .plantDrinks: ["Oat-based drinks", "Plant-based milk alternatives", "Cereal-based drinks"]
        case .chocolateSpreads: ["Chocolate spreads", "Sweet spreads"]
        case .darkChocolate: ["Dark chocolates"]
        }
    }

    #if DEBUG
    var kassalappQueries: [String] {
        switch self {
        case .plantDrinks: ["havredrikk", "soyadrikk"]
        case .chocolateSpreads: ["sjokoladepålegg", "sjokade"]
        case .darkChocolate: ["mørk sjokolade", "melkefri sjokolade"]
        }
    }

    #endif

    func matches(_ product: ScannedProduct) -> Bool {
        let name = product.name.lowercased()
        let matchesCategory = ProductCategoryMatching.hasOverlap(product.categoryLabels, categories)
        switch self {
        case .plantDrinks:
            return (matchesCategory || ["havredrikk", "soyadrikk"].contains(where: name.contains))
                && !ProductCategoryMatching.hasOverlap(product.categoryLabels, ["Cow milks", "Flavoured oat-based drinks"])
        case .chocolateSpreads:
            let isChocolateSpread = ProductCategoryMatching.hasOverlap(product.categoryLabels, ["Chocolate spreads", "Sjokoladepålegg"])
                || name.contains("sjokoladepålegg") || name.contains("chocolate spread")
            return isChocolateSpread && !ProductCategoryMatching.hasOverlap(product.categoryLabels, [
                "Hazelnut spreads", "Cocoa and hazelnuts spreads", "Peanut butters", "Almond spreads"
            ])
        case .darkChocolate:
            let isChocolate = ProductCategoryMatching.hasOverlap(product.categoryLabels, ["Sjokolade", "Kokesjokolade"])
            let hasDarkDescription = name.contains("mørk") || name.contains("dark")
                || name.range(of: #"\b(?:[6-9][0-9]|100)\s*%"#, options: .regularExpression) != nil
            return (matchesCategory || (isChocolate && hasDarkDescription))
                && !name.contains("melkesjokolade") && !name.contains("milk chocolate")
                && !ProductCategoryMatching.hasOverlap(product.categoryLabels, ["Milk chocolates", "Chocolate bars with fillings"])
        }
    }
}

enum NorwegianProductType: CaseIterable {
    case bread
    case crispbread
    case pasta
    case pizza
    case chocolateSpread

    private var names: Set<String> {
        switch self {
        case .bread: ["brød", "brødet", "kneipp", "kneippbrød", "grovbrød", "havrebrød", "surdeigsbrød", "sandwichbrød", "loff", "formloff"]
        case .crispbread: ["knekkebrød", "knekkebrødet"]
        case .pasta: ["pasta", "spagetti", "spaghetti", "makaroni", "penne", "fusilli"]
        case .pizza: ["pizza"]
        case .chocolateSpread: ["sjokoladepålegg"]
        }
    }

    private var category: String {
        switch self {
        case .bread: "Breads"
        case .crispbread: "Crispbreads"
        case .pasta: "Dry pasta"
        case .pizza: "Pizzas"
        case .chocolateSpread: "Chocolate spreads"
        }
    }

    private static let excludedWords: Set<String> = [
        "miks", "mix", "melblanding", "brødmiks", "brødblanding", "pizzabunn", "pizzadeig", "pizzasaus",
        "salat", "griljermel", "brødkrutonger", "croutons"
    ]

    static func inferred(from name: String) -> Self? {
        let words = productWords(name)
        guard words.isDisjoint(with: excludedWords) else { return nil }
        let types = allCases.filter { !$0.names.isDisjoint(with: words) }
        return types.count == 1 ? types.first : nil
    }

    func searchCategories(for profile: UserProfile) -> [String] {
        guard profile.allergenIDs.contains("gluten") else { return [category] }
        switch self {
        case .bread: return ["Gluten-free breads", category]
        case .crispbread: return ["Gluten-free crispbreads", category]
        case .pasta: return ["Gluten-free dry pasta", category]
        case .pizza, .chocolateSpread: return [category]
        }
    }

    func matches(_ product: ScannedProduct, profile: UserProfile) -> Bool {
        let words = Self.productWords(product.name)
        guard words.isDisjoint(with: Self.excludedWords) else { return false }
        let categories = searchCategories(for: profile)
        if categories.count > 1,
           !ProductCategoryMatching.hasOverlap(product.categoryLabels, [categories[0]]),
           words.isDisjoint(with: ["glutenfri", "glutenfritt", "glutenfrie"]) {
            return false
        }
        if self == .bread && ProductCategoryMatching.hasOverlap(
            product.categoryLabels,
            ["Crispbreads", "Bread rolls", "Flatbreads", "Breadsticks", "Bread mixes"]
        ) {
            return false
        }
        if let inferredType = Self.inferred(from: product.name) {
            return self == inferredType
        }
        return ProductCategoryMatching.hasOverlap(product.categoryLabels, [category])
    }

    private static func productWords(_ name: String) -> Set<String> {
        Set(name.lowercased().split { !$0.isLetter }.map(String.init))
    }
}

enum AlternativeRankingService {
    static func rank(
        candidates: [ScannedProduct],
        comparedTo sourceProduct: ScannedProduct,
        profile: UserProfile,
        localBarcodes: Set<String> = [],
        language: AppLanguage = .current
    ) -> [AlternativeProduct] {
        let normalizedLocalBarcodes = Set(localBarcodes.map { ProductDataCompleteness.normalizedText($0) ?? $0 })
        let preferredCategories = AlternativeProductService.categoryCandidates(for: sourceProduct)
        return candidates.compactMap { candidate in
            let assessment = assessment(for: candidate, profile: profile, language: language)

            guard assessment.result.level != .avoid else {
                return nil
            }

            return AlternativeProduct(
                product: candidate,
                assessment: assessment,
                categoryMatchDepth: ProductCategoryMatching.overlapCount(candidate.categoryLabels, sourceProduct.categoryLabels),
                isFromHistory: normalizedLocalBarcodes.contains(ProductDataCompleteness.normalizedText(candidate.barcode) ?? candidate.barcode),
                recommendationReasons: recommendationReasons(
                    for: candidate,
                    assessment: assessment,
                    sourceProduct: sourceProduct
                )
            )
        }
        .sorted { lhs, rhs in
            let lhsPriority = priority(for: lhs.assessment.result.level)
            let rhsPriority = priority(for: rhs.assessment.result.level)
            if lhsPriority != rhsPriority {
                return lhsPriority < rhsPriority
            }

            let lhsCategory = preferredCategories.firstIndex {
                ProductCategoryMatching.hasOverlap(lhs.product.categoryLabels, [$0])
            } ?? preferredCategories.count
            let rhsCategory = preferredCategories.firstIndex {
                ProductCategoryMatching.hasOverlap(rhs.product.categoryLabels, [$0])
            } ?? preferredCategories.count
            if lhsCategory != rhsCategory {
                return lhsCategory < rhsCategory
            }

            if lhs.categoryMatchDepth != rhs.categoryMatchDepth {
                return lhs.categoryMatchDepth > rhs.categoryMatchDepth
            }

            if lhs.assessment.completenessScore != rhs.assessment.completenessScore {
                return lhs.assessment.completenessScore > rhs.assessment.completenessScore
            }

            let lhsDate = lhs.product.lastModifiedAt ?? .distantPast
            let rhsDate = rhs.product.lastModifiedAt ?? .distantPast
            if lhsDate != rhsDate {
                return lhsDate > rhsDate
            }

            return sortName(for: lhs.product).localizedCaseInsensitiveCompare(sortName(for: rhs.product)) == .orderedAscending
        }
    }

    static func assessment(
        for product: ScannedProduct,
        profile: UserProfile?,
        language: AppLanguage = .current
    ) -> ProductSafetyAssessment {
        let safetyResult = SafetyAnalyzer.analyze(product: product, profile: profile, language: language)

        let hasIngredients = hasIngredientData(product)
        let hasAllergenData = hasAllergenOrTraceData(product)
        let hasCategoryData = hasCategoryData(product)

        let completenessScore = [hasIngredients, hasAllergenData, hasCategoryData].filter { $0 }.count

        let dataQuality: ProductDataQuality
        if hasIngredients && hasAllergenData {
            dataQuality = .highConfidence
        } else if completenessScore > 0 {
            dataQuality = .limitedInformation
        } else {
            dataQuality = .unknown
        }

        return ProductSafetyAssessment(
            result: safetyResult,
            dataQuality: dataQuality,
            completenessScore: completenessScore
        )
    }

    static func preferredProduct(between lhs: ScannedProduct, and rhs: ScannedProduct) -> ScannedProduct {
        let lhsScore = completenessScore(for: lhs)
        let rhsScore = completenessScore(for: rhs)
        if lhsScore != rhsScore {
            return lhsScore > rhsScore ? lhs : rhs
        }

        let lhsDate = lhs.lastModifiedAt ?? .distantPast
        let rhsDate = rhs.lastModifiedAt ?? .distantPast
        if lhsDate != rhsDate {
            return lhsDate > rhsDate ? lhs : rhs
        }

        let lhsLastScanned = lhs.lastScanned
        let rhsLastScanned = rhs.lastScanned
        if lhsLastScanned != rhsLastScanned {
            return lhsLastScanned > rhsLastScanned ? lhs : rhs
        }

        return sortName(for: lhs).localizedCaseInsensitiveCompare(sortName(for: rhs)) == .orderedDescending ? rhs : lhs
    }

    static func completenessScore(for product: ScannedProduct) -> Int {
        let hasIngredients = hasIngredientData(product)
        let hasAllergenData = hasAllergenOrTraceData(product)
        let hasCategoryData = hasCategoryData(product)

        return [hasIngredients, hasAllergenData, hasCategoryData].filter { $0 }.count
    }

    private static func hasIngredientData(_ product: ScannedProduct) -> Bool {
        ProductDataCompleteness.hasText(product.ingredientsText)
    }

    private static func hasAllergenOrTraceData(_ product: ScannedProduct) -> Bool {
        !ProductTagFormatting.normalizedTags(product.allergens).isEmpty
        || !ProductTagFormatting.normalizedTags(product.traces).isEmpty
    }

    private static func hasCategoryData(_ product: ScannedProduct) -> Bool {
        !ProductCategoryMatching.uniqueLabels(product.categoryLabels).isEmpty
    }

    private static func sortName(for product: ScannedProduct) -> String {
        ProductDataCompleteness.normalizedText(product.name) ?? product.name
    }

    static func recommendationReasons(
        for product: ScannedProduct,
        assessment: ProductSafetyAssessment,
        sourceProduct: ScannedProduct
    ) -> [AppTextKey] {
        var reasons: [AppTextKey] = []

        if ProductCategoryMatching.hasOverlap(product.categoryLabels, sourceProduct.categoryLabels) {
            reasons.append(.alternativeReasonSameCategory)
        }

        if assessment.dataQuality == .highConfidence {
            reasons.append(.alternativeReasonBetterData)
        }

        if assessment.result.level == .compatible {
            reasons.append(.alternativeReasonNoConflicts)
        }

        return reasons
    }

    private static func priority(for level: SafetyLevel) -> Int {
        switch level {
        case .compatible:
            return 0
        case .caution:
            return 1
        case .unknown:
            return 2
        case .avoid:
            return 3
        }
    }
}
