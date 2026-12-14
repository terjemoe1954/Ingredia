#if INGREDIA_GLASSES_INTERNAL
import Testing
@testable import Ingredia

@MainActor
struct GlassesResultMessageTests {
    @Test(arguments: [AppLanguage.norwegian, .english, .thai])
    func positiveAndTraceFindingsSurviveIncompleteData(language: AppLanguage) throws {
        let direct = try #require(AllergenDefinition.byID("milk")).localizedName(for: language)
        let trace = try #require(AllergenDefinition.byID("nuts")).localizedName(for: language)
        let assessment = ProductSafetyAssessment(
            result: SafetyResult(level: .avoid, findings: [
                SafetyFinding(allergenName: direct, reason: AppText.text(.registeredAsIngredient, language: language), severe: true),
                // Trace severity depends on the profile; it must still be described as traces.
                SafetyFinding(allergenName: trace, reason: AppText.text(.registeredAsTrace, language: language), severe: true)
            ], note: ""), dataQuality: .limitedInformation, completenessScore: 1
        )
        let text = GlassesResultMessage.text(assessment: assessment, hasSelectedAllergens: true, language: language)
        #expect(text.contains(direct))
        #expect(text.contains(trace))
        #expect(text.contains(AppText.glassesMessage(.insufficient, language: language)))
        #expect(!text.contains(AppText.glassesMessage(.noMatches, language: language)))
        #expect(text.hasSuffix(AppText.glassesMessage(.checkPackaging, language: language)))
    }

    @Test(arguments: [AppLanguage.norwegian, .english, .thai])
    func absentOrEmptyProfileCannotProduceNoMatch(language: AppLanguage) {
        let assessment = ProductSafetyAssessment(result: SafetyResult(level: .compatible, findings: [], note: ""), dataQuality: .highConfidence, completenessScore: 3)
        let text = GlassesResultMessage.text(assessment: assessment, hasSelectedAllergens: false, language: language)
        #expect(text.contains(AppText.glassesMessage(.noProfile, language: language)))
        #expect(!text.contains(AppText.glassesMessage(.noMatches, language: language)))
    }

    @Test(arguments: [AppLanguage.norwegian, .english, .thai])
    func unknownAndNoMatchRemainDifferent(language: AppLanguage) {
        let unknown = ProductSafetyAssessment(result: SafetyResult(level: .unknown, findings: [], note: ""), dataQuality: .highConfidence, completenessScore: 3)
        let noMatch = ProductSafetyAssessment(result: SafetyResult(level: .compatible, findings: [], note: ""), dataQuality: .highConfidence, completenessScore: 3)
        #expect(GlassesResultMessage.text(assessment: unknown, hasSelectedAllergens: true, language: language).contains(AppText.glassesMessage(.insufficient, language: language)))
        #expect(GlassesResultMessage.text(assessment: noMatch, hasSelectedAllergens: true, language: language).contains(AppText.glassesMessage(.noMatches, language: language)))
        #expect(GlassesResultMessage.failure(.offline, language: language) != GlassesResultMessage.failure(.notFound, language: language))
        #expect(GlassesResultMessage.failure(.timeout, language: language) != GlassesResultMessage.failure(.lookupFailed, language: language))
    }
}
#endif
