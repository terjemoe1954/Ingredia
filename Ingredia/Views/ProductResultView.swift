import SwiftData
import SwiftUI

struct ProductResultView: View {
    private static let hideUnknownAlternativesStorageKey = "hideUnknownAlternatives"

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppLanguage.storageKey) private var selectedLanguage = AppLanguage.norwegian.rawValue
    @AppStorage(Self.hideUnknownAlternativesStorageKey) private var hideUnknownAlternatives = true
    @Query(sort: \ScannedProduct.lastScanned, order: .reverse) private var cachedProducts: [ScannedProduct]

    let product: ScannedProduct
    let profile: UserProfile?
    let showsAlternatives: Bool
    let showsGlassesSpeech: Bool

    init(product: ScannedProduct, profile: UserProfile?, showsAlternatives: Bool = true, showsGlassesSpeech: Bool = false) {
        self.product = product
        self.profile = profile
        self.showsAlternatives = showsAlternatives
        self.showsGlassesSpeech = showsGlassesSpeech
    }

    @State private var isLoadingAlternatives = false
    @State private var alternativesErrorMessage: String?
    @State private var alternativeOutcome: AlternativeLookupOutcome?
    @State private var selectedAlternativeProduct: ScannedProduct?
    #if INGREDIA_GLASSES_INTERNAL
    @Environment(\.scenePhase) private var scenePhase
    @State private var glassesSpeech = GlassesSpeechController()
    #endif
    @ScaledMetric(relativeTo: .body) private var productImageSize: CGFloat = 96

    private var productAssessment: ProductSafetyAssessment {
        AlternativeRankingService.assessment(for: product, profile: profile, language: language)
    }

    private var result: SafetyResult {
        productAssessment.result
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    productHeroCard
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                }

                Section(AppText.text(.assessment, language: language)) {
                    VStack(alignment: .leading, spacing: 16) {
                        assessmentSummary
                        Divider()
                        dataQualityDetails
                    }
                    .padding(.vertical, 8)
                }

                #if INGREDIA_GLASSES_INTERNAL
                if showsGlassesSpeech || !showsAlternatives {
                    Section {
                        GlassesSpeechView(text: GlassesResultMessage.text(
                            assessment: productAssessment,
                            hasSelectedAllergens: profile?.allergenIDs.isEmpty == false,
                            language: language
                        ), language: language, speech: glassesSpeech)
                    }
                }
                #endif

                if !result.findings.isEmpty {
                    Section(AppText.text(.profileMatches, language: language)) {
                        ForEach(result.findings) { finding in
                            findingRow(finding)
                        }
                    }
                }

                if showsAlternatives {
                    Section(AppText.text(.betterAlternatives, language: language)) {
                        if isLoadingAlternatives {
                            ProgressView(AppText.text(.lookingForAlternatives, language: language))
                        } else if let alternativesErrorMessage {
                            VStack(alignment: .leading, spacing: 12) {
                                infoMessage(alternativesErrorMessage)

                                Button(AppText.text(.alternativeRetry, language: language)) {
                                    Task {
                                        await loadAlternatives()
                                    }
                                }
                                .font(.subheadline.weight(.semibold))
                            }
                        } else if let alternativeOutcome {
                            switch alternativeOutcome {
                            case .results(let products), .cachedResults(let products):
                                if case .cachedResults = alternativeOutcome {
                                    infoMessage(alternativeOutcome.message(language: language))
                                }

                                Toggle(
                                    AppText.text(.alternativeFilterHideUnknown, language: language),
                                    isOn: $hideUnknownAlternatives
                                )
                                .font(.subheadline)

                                HStack(alignment: .firstTextBaseline) {
                                    Text(AppText.text(.alternativeFilterOnlyKnown, language: language))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                    Spacer()

                                    if !hideUnknownAlternatives {
                                        Button(AppText.text(.alternativeResetFilters, language: language)) {
                                            hideUnknownAlternatives = true
                                        }
                                        .font(.caption.weight(.semibold))
                                    }
                                }

                                if filteredAlternatives(from: products).isEmpty {
                                    infoMessage(AppText.text(.alternativeNoMatches, language: language))
                                } else {
                                    ForEach(filteredAlternatives(from: products)) { alternative in
                                        Button {
                                            selectedAlternativeProduct = persistViewedAlternative(alternative.product)
                                        } label: {
                                            AlternativeRow(alternative: alternative, language: language)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            default:
                                infoMessage(alternativeOutcome.message(language: language))
                            }
                        }
                    }

                }

                if !product.ingredientsText.isEmpty {
                    Section(AppText.text(.ingredients, language: language)) {
                        Text(product.ingredientsText)
                    }
                }

                if !product.allergens.isEmpty {
                    Section(AppText.text(.registeredAllergens, language: language)) {
                        Text(product.allergens.joined(separator: ", "))
                    }
                }

                if !product.traces.isEmpty {
                    Section(AppText.text(.mayContainTracesOf, language: language)) {
                        Text(product.traces.joined(separator: ", "))
                    }
                }

                if hasLimitedProductData {
                    Section {
                        limitedDataCard
                    }
                }

                Section(AppText.text(.importantToCheck, language: language)) {
                    Text(AppText.text(.advisoryDisclaimer, language: language))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    EmptyView()
                }
            }
            .navigationTitle(AppText.text(.product, language: language))
            #if INGREDIA_GLASSES_INTERNAL
            .task {
                if showsGlassesSpeech || !showsAlternatives { glassesSpeech.startObserving() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { glassesSpeech.stop() }
            }
            .onChange(of: selectedLanguage) { _, _ in glassesSpeech.stop() }
            .onDisappear { glassesSpeech.endObserving() }
            #endif
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $selectedAlternativeProduct) { selectedProduct in
                ProductResultView(product: selectedProduct, profile: profile)
            }
            .task(id: alternativesTaskID) {
                await loadAlternatives()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppText.text(.done, language: language)) { dismiss() }
                }
            }
        }
    }

    @MainActor
    private func loadAlternatives() async {
        guard showsAlternatives else { return }
        isLoadingAlternatives = true
        alternativesErrorMessage = nil
        alternativeOutcome = nil

        do {
            let cachedAlternatives = AlternativeProductCacheStore.shared.products(for: product.barcode)
            let outcome = try await AlternativeProductService.shared.alternatives(
                for: product,
                profile: profile,
                cachedProducts: cachedProducts,
                cachedAlternatives: cachedAlternatives,
                language: language
            )
            alternativeOutcome = outcome

            if case .results(let alternatives) = outcome {
                AlternativeProductCacheStore.shared.save(
                    alternatives.map(\.product),
                    for: product.barcode
                )
            }
        } catch {
            alternativesErrorMessage = AppText.text(.alternativeFetchFailed, language: language)
        }

        isLoadingAlternatives = false
    }

    @MainActor
    private func persistViewedAlternative(_ product: ScannedProduct) -> ScannedProduct {
        let barcode = product.barcode
        let descriptor = FetchDescriptor<ScannedProduct>(
            predicate: #Predicate { $0.barcode == barcode }
        )

        if let existing = try? modelContext.fetch(descriptor).first {
            existing.updateProductData(from: product)
            try? modelContext.save()
            return existing
        }

        let savedProduct = product.copyForStorage()
        modelContext.insert(savedProduct)
        try? modelContext.save()
        return savedProduct
    }

    private func filteredAlternatives(from products: [AlternativeProduct]) -> [AlternativeProduct] {
        guard hideUnknownAlternatives else {
            return products
        }

        return products.filter { $0.assessment.result.level != .unknown }
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: selectedLanguage) ?? .norwegian
    }

    private var alternativesTaskID: String {
        "\(product.barcode)-\(language.rawValue)"
    }

    private var productHeroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(AppText.text(.productOverviewTitle, language: language))
                .font(.headline)
                .foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 16) {
                productImage

                VStack(alignment: .leading, spacing: 8) {
                    Text(product.displayName(language: language))
                        .font(.title2.weight(.bold))

                    if !product.brands.isEmpty {
                        Text(product.brands)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

            VStack(alignment: .leading, spacing: 4) {
                Text(AppText.text(.scannedBarcode, language: language))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(product.barcode)
                    .font(.caption.monospaced())
                    .foregroundStyle(.primary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(AppText.text(.dataSource, language: language))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(product.sourceProviderName)
                    .font(.caption)
                    .foregroundStyle(.primary)

                if product.hasMergedSourceProviders {
                    Text(AppText.text(.dataSourceMergedDescription, language: language))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .accessibilityElement(children: .combine)
    }

    private var productImage: some View {
        Group {
            if let urlString = product.imageURLString,
               let url = URL(string: urlString) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFit()
                } placeholder: {
                    ProgressView()
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.title2)
                    Text(AppText.text(.noImageAvailable, language: language))
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
                .padding(8)
            }
        }
        .frame(width: productImageSize, height: productImageSize)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(.systemBackground))
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityHidden(true)
    }

    private var assessmentSummary: some View {
        let assessmentColor = result.level == .unknown ? Color.orange : result.level.color
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: result.level.systemImage)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(assessmentColor)

                Text(result.level.title(language: language))
                    .font(.title3.weight(.bold))
            }

            Text(result.note)
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(assessmentColor.opacity(0.12))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [
                AppText.text(.assessment, language: language),
                "\(AppText.text(.accessibilityStatus, language: language)): \(result.level.title(language: language))",
                result.note
            ].joined(separator: ", ")
        )
    }

    private func findingRow(_ finding: SafetyFinding) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: finding.severe ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(finding.severe ? Color.red : Color.orange)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(finding.allergenName)
                    .font(.headline)
                Text(finding.reason)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func infoMessage(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
    }

    private var dataQualityDetails: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(AppText.text(.productDataConfidence, language: language))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(productAssessment.dataQuality.title(language: language))
                    .font(.headline)
            }

            Text(productAssessment.dataQuality.detail(language: language))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(AppText.text(.sourceTrust, language: language))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                SourceTrustBadge(trustLevel: product.sourceTrustLevel, language: language)
                Text(product.sourceTrustLevel.detail(language: language))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(AppText.text(.productDataUpdated, language: language))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let lastModifiedAt = product.lastModifiedAt {
                    Text(lastModifiedAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                } else {
                    Text(AppText.text(.productDataUpdatedUnavailable, language: language))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var hasLimitedProductData: Bool {
        product.ingredientsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && product.allergens.isEmpty
        && product.traces.isEmpty
    }

    private var limitedDataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(AppText.text(.limitedProductDataTitle, language: language), systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.orange)

            Text(AppText.text(.limitedProductDataBody, language: language))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .accessibilityElement(children: .combine)
    }

}

private struct AlternativeRow: View {
    let alternative: AlternativeProduct
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(alternative.product.displayName(language: language))
                        .font(.headline)

                    if !alternative.product.brands.isEmpty {
                        Text(alternative.product.brands)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    sourceBadge
                }

                Spacer()

                safetyChip
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(sourceDetails, id: \.key) { detail in
                    let title = AppText.text(detail.key, language: language)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(detail.value)
                            .font(.subheadline)
                            .monospacedDigit()
                    }
                }
            }
            .padding(.vertical, 3)

            if let topFinding = alternative.assessment.result.findings.first {
                Text(topFinding.reason)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text(alternative.assessment.result.level == .unknown
                     ? alternative.assessment.result.note
                     : AppText.text(.noRegisteredConflictsInAvailableData, language: language))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text(
                alternative.assessment.dataQuality.title(language: language)
                + " • "
                + alternative.assessment.dataQuality.detail(language: language)
            )
                .font(.caption)
                .foregroundStyle(.tertiary)

            HStack(spacing: 8) {
                Text(AppText.text(.sourceTrust, language: language))
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                SourceTrustBadge(trustLevel: alternative.product.sourceTrustLevel, language: language)
            }

            if !alternative.recommendationReasons.isEmpty {
                Text(
                    alternative.recommendationReasons
                        .map { AppText.text($0, language: language) }
                        .joined(separator: " • ")
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [
                alternative.product.displayName(language: language),
                alternative.product.brands,
                sourceText,
                "\(AppText.text(.sourceTrust, language: language)): \(alternative.product.sourceTrustLevel.title(language: language))",
                "\(AppText.text(.accessibilityStatus, language: language)): \(alternative.assessment.result.level.title(language: language))",
                alternative.assessment.dataQuality.title(language: language),
                sourceDetails.map { "\(AppText.text($0.key, language: language)): \($0.value)" }.joined(separator: ", "),
                alternative.recommendationReasons
                    .map { AppText.text($0, language: language) }
                    .joined(separator: ", ")
            ]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        )
        .accessibilityHint(AppText.text(.accessibilityOpensProduct, language: language))
    }

    private var sourceDetails: [(key: AppTextKey, value: String)] {
        let product = alternative.product
        var fields: [(AppTextKey, String)] = [
            (.scannedBarcode, product.barcode),
            (.registeredAllergens, allergenText(product.allergens)),
            (.mayContainTracesOf, allergenText(product.traces))
        ]
        if product.sourceProviderIDs.contains("kassalapp") {
            fields.append((.declaredAbsentAllergens, allergenText(product.declaredAbsentAllergens ?? [])))
        }
        return fields
    }

    private func allergenText(_ tags: [String]) -> String {
        let names = ProductTagFormatting.normalizedTags(tags)
            .map { AllergenDefinition.byID($0)?.localizedName(for: language) ?? $0 }
        return names.isEmpty
            ? AppText.text(.allergenInformationNotReported, language: language)
            : names.joined(separator: ", ")
    }

    private var sourceBadge: some View {
        Text(sourceText)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(alternative.isFromHistory ? Color.green : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(alternative.isFromHistory ? Color.green.opacity(0.14) : Color.secondary.opacity(0.12))
            )
    }

    private var safetyChip: some View {
        HStack(spacing: 6) {
            Image(systemName: alternative.assessment.result.level.systemImage)
                .font(.caption.weight(.bold))
            Text(alternative.assessment.result.level.title(language: language))
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(alternative.assessment.result.level.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(alternative.assessment.result.level.color.opacity(0.14))
        )
    }

    private var sourceText: String {
        alternative.isFromHistory
        ? [alternative.product.sourceProviderName, AppText.text(.alternativeSourceHistory, language: language)]
            .joined(separator: " · ")
        : alternative.product.sourceProviderName
    }
}
