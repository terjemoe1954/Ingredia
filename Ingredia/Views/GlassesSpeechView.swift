#if INGREDIA_GLASSES_INTERNAL
import SwiftUI

struct GlassesSpeechView: View {
    let text: String
    let language: AppLanguage
    let speech: GlassesSpeechController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text).accessibilityIdentifier("glasses.resultMessage")
            Button(AppText.glassesSpeech(.refresh, language: language)) { speech.checkOutput() }
                .accessibilityIdentifier("glasses.checkAudio")
            if !speech.outputName.isEmpty {
                Text("\(AppText.glassesSpeech(.route, language: language)): \(speech.outputName)")
            }
            Text(AppText.glassesSpeech(speech.status, language: language))
                .font(.footnote).foregroundStyle(.secondary)
            if speech.canConfirmPhone {
                Button(AppText.glassesSpeech(.phone, language: language)) { speech.confirmPhone() }
                    .accessibilityIdentifier("glasses.confirmPhone")
            }
            if speech.canConfirmGlasses {
                Button(AppText.glassesSpeech(.glasses, language: language)) { speech.confirmGlasses() }
            }
            Button(AppText.glassesSpeech(.read, language: language)) { speech.read(text, language: language) }
                .disabled(speech.hasRead || (speech.status != .phone && speech.status != .glasses))
                .accessibilityIdentifier("glasses.readResult")
            Button(AppText.glassesSpeech(.stop, language: language)) { speech.stop() }
                .accessibilityIdentifier("glasses.stopSpeech")
        }
        .buttonStyle(.borderless)
    }
}
#endif
