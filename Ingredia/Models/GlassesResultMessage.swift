#if INGREDIA_GLASSES_INTERNAL
import Foundation

enum GlassesMessageKey {
    case contains, traces, noMatches, insufficient, noProfile, checkPackaging
    case notFound, offline, timeout, lookupFailed
}

extension AppText {
    /// Complete sentences shared by the internal screen and future speech output.
    static func glassesMessage(_ key: GlassesMessageKey, language: AppLanguage) -> String {
        let texts: (String, String, String)
        switch key {
        case .contains:
            texts = ("Produktdataene oppgir at varen inneholder: {allergens}.",
                     "Product information lists these ingredients: {allergens}.",
                     "ข้อมูลสินค้าระบุว่ามีส่วนประกอบต่อไปนี้: {allergens}")
        case .traces:
            texts = ("Produktdataene oppgir at varen kan inneholde spor av: {allergens}.",
                     "Product information says the product may contain traces of: {allergens}.",
                     "ข้อมูลสินค้าระบุว่าอาจมีสารต่อไปนี้ปนเปื้อน: {allergens}")
        case .noMatches:
            texts = ("Ingen treff mot profilen i tilgjengelige opplysninger.",
                     "No matches against the profile in the available information.",
                     "ไม่พบสารที่ตรงกับโปรไฟล์ในข้อมูลที่มีอยู่")
        case .insufficient:
            texts = ("Opplysningene er utilstrekkelige for en fullstendig vurdering.",
                     "There is insufficient information for a complete assessment.",
                     "ข้อมูลไม่เพียงพอสำหรับการประเมินอย่างครบถ้วน")
        case .noProfile:
            texts = ("Ingen allergener er valgt i profilen. Varen kan ikke vurderes mot allergiene dine.",
                     "No allergens are selected in the profile. The product cannot be assessed against your allergies.",
                     "ยังไม่ได้เลือกสารก่อภูมิแพ้ในโปรไฟล์ จึงไม่สามารถประเมินสินค้าเทียบกับอาการแพ้ของคุณได้")
        case .checkPackaging:
            texts = ("Sjekk emballasjen.", "Check the packaging.", "ตรวจสอบฉลากบนบรรจุภัณฑ์")
        case .notFound:
            texts = ("Produktet ble ikke funnet.", "Product not found.", "ไม่พบสินค้า")
        case .offline:
            texts = ("Ingen nettforbindelse. Produktopplysninger kunne ikke hentes.",
                     "No network connection. Product information could not be retrieved.",
                     "ไม่มีการเชื่อมต่อเครือข่าย ไม่สามารถดึงข้อมูลสินค้าได้")
        case .timeout:
            texts = ("Skanningen eller oppslaget tok for lang tid.", "The scan or lookup timed out.", "หมดเวลาสแกนหรือค้นหาข้อมูล")
        case .lookupFailed:
            texts = ("Produktopplysninger kunne ikke hentes.", "Product information could not be retrieved.", "ไม่สามารถดึงข้อมูลสินค้าได้")
        }
        switch language {
        case .norwegian: return texts.0
        case .english: return texts.1
        case .thai: return texts.2
        }
    }
}

/// A presentation of the existing assessment, never a second allergen classifier.
struct GlassesResultMessage {
    static func text(assessment: ProductSafetyAssessment, hasSelectedAllergens: Bool, language: AppLanguage) -> String {
        func localized(_ key: GlassesMessageKey) -> String { AppText.glassesMessage(key, language: language) }
        var sentences: [String] = []
        let directReason = AppText.text(.registeredAsIngredient, language: language)
        let traceReason = AppText.text(.registeredAsTrace, language: language)
        let findings = assessment.result.findings
        for (reason, key) in [(directReason, GlassesMessageKey.contains), (traceReason, .traces)] {
            let names = findings.filter { $0.reason == reason }.map(\.allergenName)
            if !names.isEmpty {
                let localeID = language == .norwegian ? "nb_NO" : language == .english ? "en_US" : "th_TH"
                let list = names.formatted(.list(type: .and).locale(Locale(identifier: localeID)))
                sentences.append(localized(key).replacingOccurrences(of: "{allergens}", with: list))
            }
        }
        // Preserve any future finding kinds instead of silently turning them into no-match.
        for finding in findings where finding.reason != directReason && finding.reason != traceReason {
            sentences.append("\(finding.allergenName): \(finding.reason).")
        }
        if !hasSelectedAllergens {
            sentences.append(localized(.noProfile))
        } else if assessment.result.level == .unknown || assessment.dataQuality != .highConfidence {
            sentences.append(localized(.insufficient))
        } else if findings.isEmpty {
            sentences.append(localized(.noMatches))
        }
        sentences.append(localized(.checkPackaging))
        return sentences.joined(separator: " ")
    }

    static func failure(_ status: GlassesTestTextKey, language: AppLanguage) -> String? {
        let key: GlassesMessageKey
        switch status {
        case .notFound: key = .notFound
        case .offline: key = .offline
        case .timeout: key = .timeout
        case .lookupFailed, .failed: key = .lookupFailed
        default: return nil
        }
        return AppText.glassesMessage(key, language: language) + " "
            + AppText.glassesMessage(.checkPackaging, language: language)
    }
}
#endif
