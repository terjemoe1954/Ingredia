#if INGREDIA_GLASSES_INTERNAL
import Testing
@testable import Ingredia

@MainActor
struct GlassesSpeechTests {
    @Test func speechRequiresExplicitRouteConfirmation() {
        var authorization = GlassesSpeechAuthorization()
        let accepted1 = !authorization.consume(route: "phone", voiceAvailable: true)
        #expect(accepted1)
        authorization.confirm(route: "phone")
        let accepted2 = authorization.consume(route: "phone", voiceAvailable: true)
        #expect(accepted2)
    }

    @Test func cameraOrAnotherBluetoothDeviceCannotAuthorizeAudio() {
        var authorization = GlassesSpeechAuthorization()
        authorization.confirm(route: "glasses-a")
        let accepted3 = !authorization.consume(route: "glasses-b", voiceAvailable: true)
        #expect(accepted3)
        let accepted4 = !authorization.consume(route: "phone", voiceAvailable: true)
        #expect(accepted4)
    }

    @Test func missingVoiceDoesNotReadOrConsumeResult() {
        var authorization = GlassesSpeechAuthorization()
        authorization.confirm(route: "phone")
        let accepted5 = !authorization.consume(route: "phone", voiceAvailable: false)
        #expect(accepted5)
        let accepted6 = authorization.consume(route: "phone", voiceAvailable: true)
        #expect(accepted6)
    }

    @Test func oneUtterancePerResultEvenAfterReconfirmation() {
        var authorization = GlassesSpeechAuthorization()
        authorization.confirm(route: "phone")
        let accepted7 = authorization.consume(route: "phone", voiceAvailable: true)
        #expect(accepted7)
        authorization.confirm(route: "phone")
        let accepted8 = !authorization.consume(route: "phone", voiceAvailable: true)
        #expect(accepted8)
    }

    @Test func interruptionOrRouteChangeCannotReplayOldResult() {
        var authorization = GlassesSpeechAuthorization()
        authorization.confirm(route: "glasses")
        authorization.invalidate()
        authorization.confirm(route: "phone")
        let accepted9 = !authorization.consume(route: "phone", voiceAvailable: true)
        #expect(accepted9)
        var nextResult = GlassesSpeechAuthorization()
        nextResult.confirm(route: "phone")
        let accepted10 = nextResult.consume(route: "phone", voiceAvailable: true)
        #expect(accepted10)
    }

    @Test func controllerStartsSilentAndStopConsumesResult() {
        let controller = GlassesSpeechController()
        #expect(controller.status == .off)
        #expect(!controller.canConfirmPhone)
        #expect(!controller.canConfirmGlasses)
        controller.stop()
        #expect(controller.hasRead)
        controller.endObserving()
    }
}
#endif
