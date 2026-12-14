#if INGREDIA_GLASSES_INTERNAL
import AVFAudio
import Foundation
import Observation

enum GlassesSpeechKey {
    case off, phone, glasses, read, stop, refresh, unavailable, missingVoice, routeChanged, route
}

extension AppText {
    static func glassesSpeech(_ key: GlassesSpeechKey, language: AppLanguage) -> String {
        let texts: (String, String, String)
        switch key {
        case .off: texts = ("Tale av", "Speech off", "ปิดเสียงพูด")
        case .phone: texts = ("Velg telefonhøyttaler som reserve", "Choose phone speaker as fallback", "เลือกลำโพงโทรศัพท์เป็นเสียงสำรอง")
        case .glasses: texts = ("Bekreft denne Bluetooth-utgangen som brillene", "Confirm this Bluetooth output is the glasses", "ยืนยันว่าอุปกรณ์เสียง Bluetooth นี้คือแว่นตา")
        case .read: texts = ("Les opp resultatet", "Read result aloud", "อ่านผลลัพธ์ออกเสียง")
        case .stop: texts = ("Stopp tale", "Stop speech", "หยุดเสียงพูด")
        case .refresh: texts = ("Kontroller lydutgang", "Check audio output", "ตรวจสอบอุปกรณ์เสียง")
        case .unavailable: texts = ("Velg lydutgang i Kontrollsenter og kontroller den her før opplesing.", "Choose an audio output in Control Center, then check it here before speaking.", "เลือกอุปกรณ์เสียงในศูนย์ควบคุม แล้วตรวจสอบที่นี่ก่อนอ่านออกเสียง")
        case .missingVoice: texts = ("Ingen stemme for valgt språk er tilgjengelig. Resultatet står på skjermen.", "No voice is available for the selected language. The result remains on screen.", "ไม่มีเสียงสำหรับภาษาที่เลือก ผลลัพธ์ยังแสดงอยู่บนหน้าจอ")
        case .routeChanged: texts = ("Talen er stoppet. Bekreft lydutgangen på nytt for neste resultat.", "Speech stopped. Confirm the audio output again for the next result.", "หยุดเสียงพูดแล้ว ยืนยันอุปกรณ์เสียงอีกครั้งสำหรับผลลัพธ์ถัดไป")
        case .route: texts = ("Lydutgang", "Audio output", "อุปกรณ์เสียง")
        }
        switch language {
        case .norwegian: return texts.0
        case .english: return texts.1
        case .thai: return texts.2
        }
    }
}

/// Authorization is bound to an exact route and one visible result.
struct GlassesSpeechAuthorization {
    private(set) var confirmedRoute: String?
    private(set) var consumed = false

    mutating func confirm(route: String) { confirmedRoute = route }
    mutating func invalidate() { confirmedRoute = nil; consumed = true }
    mutating func consume(route: String, voiceAvailable: Bool) -> Bool {
        guard !consumed, voiceAvailable, confirmedRoute == route else { return false }
        consumed = true
        return true
    }
}

@MainActor
@Observable
final class GlassesSpeechController {
    private(set) var outputName = ""
    private(set) var canConfirmPhone = false
    private(set) var canConfirmGlasses = false
    private(set) var hasRead = false
    private(set) var status: GlassesSpeechKey = .off
    @ObservationIgnored private var authorization = GlassesSpeechAuthorization()
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var observers: [Task<Void, Never>] = []

    func startObserving() {
        guard observers.isEmpty else { return }
        for name in [AVAudioSession.routeChangeNotification, AVAudioSession.interruptionNotification,
                     AVAudioSession.mediaServicesWereResetNotification] {
            observers.append(Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name) {
                    guard let self else { return }
                    if self.authorization.confirmedRoute != nil || self.hasRead {
                        self.stop()
                        self.status = .routeChanged
                    }
                    self.refreshDescription()
                }
            })
        }
    }

    func checkOutput() {
        do {
            let audio = AVAudioSession.sharedInstance()
            // Output only: no recording category or microphone permission.
            try audio.setCategory(.playback, mode: .spokenAudio)
            try audio.setActive(true)
            refreshDescription()
            status = .unavailable
        } catch {
            status = .unavailable
        }
    }

    private func refreshDescription() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        outputName = outputs.map(\.portName).joined(separator: ", ")
        canConfirmPhone = outputs.count == 1 && outputs.first?.portType == .builtInSpeaker
        canConfirmGlasses = outputs.count == 1 && outputs.contains {
            $0.portType == .bluetoothA2DP || $0.portType == .bluetoothHFP
        }
    }

    private var routeIdentity: String {
        AVAudioSession.sharedInstance().currentRoute.outputs
            .map { "\($0.uid):\($0.portType.rawValue)" }.sorted().joined(separator: "|")
    }

    func confirmPhone() {
        refreshDescription()
        guard canConfirmPhone else { return }
        authorization.confirm(route: routeIdentity)
        status = .phone
    }

    func confirmGlasses() {
        refreshDescription()
        guard canConfirmGlasses else { return }
        // Bluetooth alone does not identify glasses. The person confirms the displayed route.
        authorization.confirm(route: routeIdentity)
        status = .glasses
    }

    func read(_ text: String, language: AppLanguage) {
        let voiceLanguage = language == .norwegian ? "nb-NO" : language == .english ? "en-US" : "th-TH"
        guard let voice = AVSpeechSynthesisVoice(language: voiceLanguage),
              voice.language.prefix(2) == voiceLanguage.prefix(2) else {
            status = .missingVoice
            return
        }
        guard authorization.consume(route: routeIdentity, voiceAvailable: true) else {
            status = .unavailable
            return
        }
        hasRead = true
        synthesizer.usesApplicationAudioSession = true
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        authorization.invalidate()
        hasRead = true
    }

    func endObserving() {
        stop()
        observers.forEach { $0.cancel() }
        observers = []
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#endif
