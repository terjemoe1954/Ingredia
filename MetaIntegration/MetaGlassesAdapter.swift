#if INGREDIA_META_SDK
import Foundation
import ImageIO
import MWDATCamera
import MWDATCore
#if !INGREDIA_GLASSES_PILOT
import MWDATMockDevice
#endif
import Observation
import Synchronization
import UIKit

@MainActor
enum MetaSDKBootstrap {
    private static var configured = false

    static func configure() throws {
        guard !configured else { return }
        do {
            try Wearables.configure()
        } catch WearablesError.alreadyConfigured {
            // The test host and feature share the same process-wide SDK.
        }
        configured = true
    }

    static func handle(_ url: URL) async throws {
        try configure()
        _ = try await Wearables.shared.handleUrl(url)
        // A callback never starts a session or a scan.
    }
}

nonisolated enum MetaScanPhase: Equatable, Sendable {
    case idle, ready, connecting, streaming, completed, stopped
    case notRegistered, permissionDenied, disconnected, timedOut, failed
}

nonisolated enum MetaAdapterError: Error {
    case timeout, disconnected, missingFixture
}

nonisolated private final class MetaFrameGate: Sendable {
    private struct State {
        var active: UUID?
        var busy = false
        var last: ContinuousClock.Instant?
    }
    private let state = Mutex(State())

    func open(_ id: UUID) {
        state.withLock { $0.active = id; $0.last = nil }
    }

    func close() {
        state.withLock { $0.active = nil }
    }

    func enter(_ id: UUID) -> Bool {
        state.withLock {
            guard $0.active == id, !$0.busy else { return false }
            let now = ContinuousClock.now
            if let last = $0.last, now < last.advanced(by: .milliseconds(200)) { return false }
            $0.busy = true
            $0.last = now
            return true
        }
    }

    func leave() {
        state.withLock { $0.busy = false }
    }
}

nonisolated private struct MetaFrameImage: Sendable {
    let data: Data
    let orientation: CGImagePropertyOrientation
}

private actor MetaFrameEncoder {
    func encode(_ frame: VideoFrame) -> MetaFrameImage? {
        guard let image = frame.makeUIImage(), let data = image.pngData() else { return nil }
        let orientation: CGImagePropertyOrientation
        switch image.imageOrientation {
        case .up: orientation = .up
        case .down: orientation = .down
        case .left: orientation = .left
        case .right: orientation = .right
        case .upMirrored: orientation = .upMirrored
        case .downMirrored: orientation = .downMirrored
        case .leftMirrored: orientation = .leftMirrored
        case .rightMirrored: orientation = .rightMirrored
        @unknown default: return nil
        }
        return MetaFrameImage(data: data, orientation: orientation)
    }
}

/// One adapter for mock and real devices; only device preparation differs.
@MainActor
@Observable
final class MetaGlassesAdapter {
    private(set) var phase = MetaScanPhase.idle
    private(set) var errorMessage: String?
    private(set) var decodedFrames = 0
    private(set) var isMock = false

    @ObservationIgnored private let model: GlassesTestSession
    @ObservationIgnored private let encoder = MetaFrameEncoder()
    @ObservationIgnored private let gate = MetaFrameGate()
    @ObservationIgnored private var selectedDevice: DeviceIdentifier?
    #if !INGREDIA_GLASSES_PILOT
    @ObservationIgnored private var mockDevice: (any MockGlasses)?
    #endif
    @ObservationIgnored private var deviceSession: DeviceSession?
    @ObservationIgnored private var camera: Camera?
    @ObservationIgnored private var listeners: [any AnyListenerToken] = []
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    @ObservationIgnored private var waiter: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var hasStreamed = false

    init(model: GlassesTestSession) {
        self.model = model
    }

    #if !INGREDIA_GLASSES_PILOT
    func prepareMock() async {
        stop()
        let preparationID = UUID()
        generation = preparationID
        phase = .connecting
        errorMessage = nil
        do {
            try MetaSDKBootstrap.configure()
            await MockDeviceKit.shared.disable()
            guard generation == preparationID, !Task.isCancelled else { return }
            MockDeviceKit.shared.enable()
            let device = try MockDeviceKit.shared.pairGlasses(model: .rayBanMeta)
            mockDevice = device
            selectedDevice = device.deviceIdentifier
            isMock = true
            guard let url = Bundle.main.url(forResource: "TestEAN13", withExtension: "mp4") else {
                throw MetaAdapterError.missingFixture
            }
            device.services.camera.setCameraFeed(fileURL: url)
            device.powerOn()
            device.unfold()
            device.don()
            try await waitForDevice(device.deviceIdentifier)
            guard generation == preparationID, !Task.isCancelled else { return }
            generation = nil
            phase = .ready
        } catch {
            guard generation == preparationID else { return }
            generation = nil
            errorMessage = error.localizedDescription
            phase = .failed
        }
    }
    #endif

    /// Explicit user action; registration may open Meta AI but never starts scanning.
    func registerRealDevice() async {
        stop()
        isMock = false
        selectedDevice = nil
        do {
            try MetaSDKBootstrap.configure()
            #if !INGREDIA_GLASSES_PILOT
            await MockDeviceKit.shared.disable()
            #endif
            try await Wearables.shared.startRegistration()
            phase = .notRegistered
        } catch {
            errorMessage = error.localizedDescription
            phase = .failed
        }
    }

    /// Permission requests are separate from silent permission checks in scan().
    func requestCameraPermission() async {
        do {
            try MetaSDKBootstrap.configure()
            phase = try await Wearables.shared.requestPermission(.camera) == .granted ? .ready : .permissionDenied
        } catch {
            errorMessage = error.localizedDescription
            phase = .failed
        }
    }

    func scan() async {
        await withTaskCancellationHandler {
            await performScan()
        } onCancel: {
            Task { @MainActor [weak self] in self?.stop() }
        }
    }

    private func performScan() async {
        stop()
        let id = UUID()
        generation = id
        errorMessage = nil
        decodedFrames = 0
        hasStreamed = false
        phase = .connecting
        deadline = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(10))
                guard let self, self.generation == id else { return }
                self.finish(.timedOut)
            } catch {}
        }
        do {
            try MetaSDKBootstrap.configure()
            let wearables = Wearables.shared
            guard wearables.registrationState == .registered else {
                finish(.notRegistered)
                return
            }
            guard try await wearables.checkPermissionStatus(.camera) == .granted else {
                finish(.permissionDenied)
                return
            }
            let deviceID: DeviceIdentifier
            if let selectedDevice {
                deviceID = selectedDevice
            } else {
                guard wearables.devices.count == 1, let only = wearables.devices.first else {
                    finish(.disconnected)
                    return
                }
                deviceID = only
            }
            try await waitForDevice(deviceID)
            guard generation == id, !Task.isCancelled else { return }
            let connection = try wearables.createSession(deviceSelector: SpecificDeviceSelector(device: deviceID))
            deviceSession = connection
            let states = connection.stateStream()
            try connection.start()
            try await waitUntilStarted(states)
            guard generation == id, !Task.isCancelled else { return }
            guard let scanID = await model.startLive(), generation == id else { return }
            guard let camera = try connection.addCamera(config: StreamConfiguration(
                videoCodec: .raw, resolution: .high, frameRate: 7
            )) else { throw MetaAdapterError.disconnected }
            self.camera = camera
            gate.open(id)

            listeners.append(connection.errorPublisher.listen { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == id else { return }
                    self.errorMessage = error.localizedDescription
                    self.finish(.disconnected)
                }
            })
            listeners.append(connection.statePublisher.listen { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == id else { return }
                    if state == .stopped || state == .paused { self.finish(.disconnected) }
                }
            })
            listeners.append(camera.stream.errorPublisher.listen { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == id else { return }
                    self.errorMessage = error.localizedDescription
                    self.finish(error == .permissionDenied ? .permissionDenied : .disconnected)
                }
            })
            listeners.append(camera.stream.statePublisher.listen { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == id else { return }
                    if state == .streaming {
                        self.hasStreamed = true
                        self.phase = .streaming
                    } else if self.hasStreamed && (state == .stopped || state == .paused) {
                        self.finish(.disconnected)
                    }
                }
            })
            listeners.append(camera.stream.videoFramePublisher.listen { [weak self, gate, encoder] frame in
                guard gate.enter(id) else { return }
                // The gate admits one task before hopping executors; extra SDK frames are dropped.
                Task { [weak self] in
                    defer { gate.leave() }
                    guard let image = await encoder.encode(frame) else { return }
                    await self?.receive(image, generation: id, scanID: scanID)
                }
            })
            await withCheckedContinuation { continuation in
                guard generation == id else { continuation.resume(); return }
                waiter = continuation
                camera.stream.start()
            }
        } catch {
            guard generation == id else { return }
            errorMessage = error.localizedDescription
            switch error {
            case MetaAdapterError.timeout:
                finish(.timedOut)
            case MetaAdapterError.disconnected:
                finish(.disconnected)
            default:
                finish(.failed)
            }
        }
    }

    private func receive(_ image: MetaFrameImage, generation id: UUID, scanID: UUID) async {
        guard generation == id else { return }
        decodedFrames += 1
        if let task = model.receiveLiveFrame(image.data, scanID: scanID, orientation: image.orientation) {
            await task.value
        }
        guard generation == id else { return }
        if !model.isScanning {
            finish(model.product == nil ? .failed : .completed, preserveResult: model.product != nil)
        }
    }

    func reportCallbackError(_ error: Error) {
        errorMessage = error.localizedDescription
        finish(.failed)
    }

    func stop() {
        finish(.stopped)
    }

    private func finish(_ phase: MetaScanPhase, preserveResult: Bool = false) {
        generation = nil
        gate.close()
        deadline?.cancel()
        deadline = nil
        if !preserveResult { model.stop() }
        let tokens = listeners
        listeners = []
        camera?.stop()
        camera = nil
        deviceSession?.stop()
        deviceSession = nil
        Task {
            for token in tokens { await token.cancel() }
        }
        self.phase = phase
        waiter?.resume()
        waiter = nil
    }

    #if !INGREDIA_GLASSES_PILOT
    func tearDownMock() async {
        stop()
        mockDevice = nil
        selectedDevice = nil
        await MockDeviceKit.shared.disable()
        isMock = false
    }
    #endif

    private func waitForDevice(_ id: DeviceIdentifier) async throws {
        let wearables = Wearables.shared
        if wearables.devices.contains(id) { return }
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                for await devices in wearables.devicesStream() {
                    if devices.contains(id) { return }
                    try Task.checkCancellation()
                }
                throw MetaAdapterError.disconnected
            }
            group.addTask {
                try await Task.sleep(for: .seconds(8))
                throw MetaAdapterError.timeout
            }
            defer { group.cancelAll() }
            _ = try await group.next()
        }
    }

    private func waitUntilStarted(_ states: AsyncStream<DeviceSessionState>) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                for await state in states {
                    if state == .started { return }
                    if state == .stopped { throw MetaAdapterError.disconnected }
                    try Task.checkCancellation()
                }
                throw MetaAdapterError.disconnected
            }
            group.addTask {
                try await Task.sleep(for: .seconds(8))
                throw MetaAdapterError.timeout
            }
            defer { group.cancelAll() }
            _ = try await group.next()
        }
    }
}
#endif
