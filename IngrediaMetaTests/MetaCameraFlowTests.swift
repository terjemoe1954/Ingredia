import Foundation
import MWDATCore
import MWDATMockDevice
import Testing
@testable import Ingredia

@Suite(.serialized)
@MainActor
struct MetaCameraFlowTests {
    @Test
    func mockHEVCStreamReachesExistingProductAndAssessment() async throws {
        let model = GlassesTestSession()
        let adapter = MetaGlassesAdapter(model: model)
        await adapter.prepareMock()
        #expect(adapter.phase == .ready)
        await adapter.scan()
        #expect(adapter.phase == .completed)
        #expect(adapter.decodedFrames >= 2)
        #expect(model.product != nil)
        if let product = model.product {
            #expect(product.barcode == "4006381333931")
            let profile = UserProfile(allergenIDs: ["milk"], rejectMayContain: true)
            #expect(SafetyAnalyzer.analyze(product: product, profile: profile).level == .avoid)
        }
        await adapter.tearDownMock()
    }

    @Test
    func mockCameraPermissionDenialDoesNotPublishPreviousProduct() async {
        let model = GlassesTestSession()
        await model.scanBarcode("4006381333931").value
        let adapter = MetaGlassesAdapter(model: model)
        await adapter.prepareMock()
        MockDeviceKit.shared.permissions.set(.camera, .denied)
        await adapter.scan()
        #expect(adapter.phase == .permissionDenied)
        #expect(model.product == nil)
        await adapter.tearDownMock()
    }

    @Test
    func blankMockStreamTimesOutWithoutPublishingAndCanReconnect() async {
        let model = GlassesTestSession()
        let adapter = MetaGlassesAdapter(model: model)
        await adapter.prepareMock()
        #expect(adapter.phase == .ready)
        let clip = Bundle.main.url(forResource: "TestBlank", withExtension: "mp4")
        #expect(clip != nil)
        if let clip {
            for case let device as any MockGlasses in MockDeviceKit.shared.pairedDevices {
                device.services.camera.setCameraFeed(fileURL: clip)
            }
        }
        await adapter.scan()
        #expect(adapter.phase == .timedOut)
        #expect(model.product == nil)
        await adapter.prepareMock()
        await adapter.scan()
        #expect(adapter.phase == .completed)
        #expect(model.product?.barcode == "4006381333931")
        await adapter.tearDownMock()
    }

    @Test
    func powerLossDuringMockStreamClearsProductAndStopsScan() async {
        let model = GlassesTestSession()
        let adapter = MetaGlassesAdapter(model: model)
        await adapter.prepareMock()
        let scan = Task { await adapter.scan() }
        for _ in 0..<300 {
            if adapter.phase == .streaming { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(adapter.phase == .streaming)
        for device in MockDeviceKit.shared.pairedDevices { device.powerOff() }
        await scan.value
        #expect(adapter.phase == .disconnected)
        #expect(model.product == nil)
        #expect(!model.isScanning)
        try? await Task.sleep(for: .milliseconds(400))
        #expect(model.product == nil)
        await adapter.tearDownMock()
    }

    @Test
    func stoppingMockScanCannotPublishLateFramesAndCanReconnect() async throws {
        let model = GlassesTestSession()
        let adapter = MetaGlassesAdapter(model: model)
        await adapter.prepareMock()
        #expect(adapter.phase == .ready)
        let scan = Task { await adapter.scan() }
        // Yield until the SDK starts connecting, then stop before a confirmed barcode.
        for _ in 0..<100 {
            if adapter.phase == .connecting || adapter.phase == .streaming { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        adapter.stop()
        await scan.value
        try await Task.sleep(for: .milliseconds(400))
        #expect(adapter.phase == .stopped)
        #expect(model.product == nil)

        await adapter.prepareMock()
        #expect(adapter.phase == .ready)
        await adapter.scan()
        #expect(adapter.phase == .completed)
        #expect(model.product?.barcode == "4006381333931")
        await adapter.tearDownMock()
    }
}
