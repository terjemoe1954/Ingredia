#if INGREDIA_GLASSES_INTERNAL
import Foundation

enum GlassesTestTextKey {
    case title, scanImage, stop, phone, testOnly, ready, scanning, stopped
    case noBarcode, multipleCodes, invalidCode, failed, notFound, timeout, offline, lookupFailed
}

extension AppText {
    static func glasses(_ key: GlassesTestTextKey, language: AppLanguage) -> String {
        let texts: (String, String, String)
        switch key {
        case .offline: return AppText.text(.productLookupOffline, language: language)
        case .lookupFailed: return AppText.text(.fetchProductFailed, language: language)
        case .title: texts = ("Smartbriller", "Smart glasses", "แว่นตาอัจฉริยะ")
        case .scanImage: texts = ("Skann testbilde", "Scan test image", "สแกนภาพทดสอบ")
        case .stop: texts = ("Stopp", "Stop", "หยุด")
        case .phone: texts = ("Bruk iPhone-skanner", "Use iPhone scanner", "ใช้เครื่องสแกน iPhone")
        case .testOnly:
            texts = ("Intern test med syntetisk vare og testprofil for melk. Bilder og resultater lagres ikke. Dette er ikke Meta-mock.",
                     "Internal test with a synthetic product and a milk test profile. Images and results are not saved. This is not Meta mock.",
                     "การทดสอบภายในด้วยสินค้าจำลองและโปรไฟล์ทดสอบการแพ้นม ไม่บันทึกภาพหรือผลลัพธ์ นี่ไม่ใช่ Meta mock")
        case .ready: texts = ("Klar for test", "Ready to test", "พร้อมทดสอบ")
        case .scanning: texts = ("Leser strekkode …", "Reading barcode …", "กำลังอ่านบาร์โค้ด …")
        case .stopped: texts = ("Skanning stoppet", "Scan stopped", "หยุดสแกนแล้ว")
        case .noBarcode: texts = ("Ingen strekkode funnet", "No barcode found", "ไม่พบบาร์โค้ด")
        case .multipleCodes: texts = ("Sikt på én strekkode", "Aim at one barcode", "เล็งไปที่บาร์โค้ดเดียว")
        case .invalidCode: texts = ("Ugyldig strekkode", "Invalid barcode", "บาร์โค้ดไม่ถูกต้อง")
        case .failed: texts = ("Bildet kunne ikke analyseres", "Could not analyze image", "ไม่สามารถวิเคราะห์ภาพได้")
        case .notFound: texts = ("Ingen syntetisk testvare for denne koden", "No synthetic test product for this code", "ไม่มีสินค้าทดสอบจำลองสำหรับรหัสนี้")
        case .timeout: texts = ("Skanningen tok for lang tid", "Scan timed out", "หมดเวลาสแกน")
        }
        switch language {
        case .norwegian: return texts.0
        case .english: return texts.1
        case .thai: return texts.2
        }
    }
}
#endif
