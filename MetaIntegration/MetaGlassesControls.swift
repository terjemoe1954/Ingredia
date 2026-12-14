#if INGREDIA_META_SDK
import SwiftUI

enum MetaTextKey {
    case testOnly, pilotOnly, connectMock, scan, register, permission
    case idle, ready, connecting, streaming, completed, stopped
    case notRegistered, denied, disconnected, timeout, failed
}

extension AppText {
    static func meta(_ key: MetaTextKey, language: AppLanguage) -> String {
        let texts: (String, String, String)
        switch key {
        case .pilotOnly: texts = ("Personlig pilot med aktiv profil og vanlige vareoppslag. Aktiver utviklermodus for brillene i Meta AI før registrering.",
                                  "Personal pilot with your active profile and normal product lookups. Enable glasses Developer Mode in Meta AI before registration.",
                                  "การทดสอบส่วนบุคคลใช้โปรไฟล์ปัจจุบันและการค้นหาสินค้าตามปกติ เปิดโหมดนักพัฒนาของแว่นตาใน Meta AI ก่อนลงทะเบียน")
        case .testOnly: texts = ("Intern test med syntetisk vare og melkeprofil. Testbildet og Meta-mock lagrer ingen testdata.",
                                 "Internal test with a synthetic product and milk profile. Test image and Meta mock save no test data.",
                                 "การทดสอบภายในด้วยสินค้าจำลองและโปรไฟล์แพ้นม ภาพทดสอบและ Meta mock ไม่บันทึกข้อมูลทดสอบ")
        case .connectMock: texts = ("Koble Meta-mock", "Connect Meta mock", "เชื่อมต่อ Meta mock")
        case .scan: texts = ("Skann vare", "Scan product", "สแกนสินค้า")
        case .register: texts = ("Registrer ekte briller i Meta AI", "Register real glasses in Meta AI", "ลงทะเบียนแว่นตาจริงใน Meta AI")
        case .permission: texts = ("Be om kameratillatelse", "Request camera permission", "ขออนุญาตใช้กล้อง")
        case .idle: texts = ("Meta: ikke tilkoblet", "Meta: not connected", "Meta: ยังไม่ได้เชื่อมต่อ")
        case .ready: texts = ("Meta: klar", "Meta: ready", "Meta: พร้อม")
        case .connecting: texts = ("Kobler til Meta …", "Connecting to Meta …", "กำลังเชื่อมต่อ Meta …")
        case .streaming: texts = ("Skanner fra brillekamera …", "Scanning glasses camera …", "กำลังสแกนจากกล้องแว่นตา …")
        case .completed: texts = ("Meta-skanning fullført", "Meta scan complete", "สแกน Meta เสร็จแล้ว")
        case .stopped: texts = ("Meta-skanning stoppet", "Meta scan stopped", "หยุดสแกน Meta แล้ว")
        case .notRegistered: texts = ("Registrering kreves. Start skanning når registreringen er fullført.",
                                      "Registration required. Start scanning after registration completes.",
                                      "ต้องลงทะเบียน เริ่มสแกนหลังจากลงทะเบียนเสร็จ")
        case .denied: texts = ("Kameratillatelse mangler", "Camera permission missing", "ยังไม่ได้รับอนุญาตให้ใช้กล้อง")
        case .disconnected: texts = ("Briller frakoblet eller ikke tilgjengelige", "Glasses disconnected or unavailable", "แว่นตาขาดการเชื่อมต่อหรือไม่พร้อมใช้งาน")
        case .timeout: texts = ("Meta-skanning tok for lang tid", "Meta scan timed out", "หมดเวลาสแกน Meta")
        case .failed: texts = ("Meta-skanning kunne ikke fullføres", "Could not complete Meta scan", "ไม่สามารถสแกน Meta ให้เสร็จได้")
        }
        switch language {
        case .norwegian: return texts.0
        case .english: return texts.1
        case .thai: return texts.2
        }
    }
}

struct MetaGlassesControls: View {
    let adapter: MetaGlassesAdapter
    let language: AppLanguage

    var body: some View {
        Section("Meta DAT 1.1.1") {
            Text(AppText.meta(statusKey, language: language))
                .accessibilityIdentifier("meta.status")
            if let error = adapter.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
            #if !INGREDIA_GLASSES_PILOT
            Button(AppText.meta(.connectMock, language: language)) {
                Task { await adapter.prepareMock() }
            }
            .disabled(isBusy)
            .accessibilityIdentifier("meta.connectMock")
            #endif
            Button(AppText.meta(.scan, language: language)) {
                Task { await adapter.scan() }
            }
            .disabled(isBusy)
            .accessibilityIdentifier("meta.scan")
            DisclosureGroup(AppText.meta(.register, language: language)) {
                Button(AppText.meta(.register, language: language)) {
                    Task { await adapter.registerRealDevice() }
                }
                Button(AppText.meta(.permission, language: language)) {
                    Task { await adapter.requestCameraPermission() }
                }
            }
            .disabled(isBusy)
        }
    }

    private var isBusy: Bool {
        adapter.phase == .connecting || adapter.phase == .streaming
    }

    private var statusKey: MetaTextKey {
        switch adapter.phase {
        case .idle: .idle
        case .ready: .ready
        case .connecting: .connecting
        case .streaming: .streaming
        case .completed: .completed
        case .stopped: .stopped
        case .notRegistered: .notRegistered
        case .permissionDenied: .denied
        case .disconnected: .disconnected
        case .timedOut: .timeout
        case .failed: .failed
        }
    }
}
#endif
