#if INGREDIA_GLASSES_INTERNAL
import SwiftData
import SwiftUI

struct SmartGlassesTestView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \UserProfile.createdAt) private var profiles: [UserProfile]
    @AppStorage(AppLanguage.storageKey) private var selectedLanguage = AppLanguage.norwegian.rawValue
    @State private var session = GlassesTestSession()
    #if !INGREDIA_GLASSES_PILOT
    @State private var testProfile = UserProfile(allergenIDs: ["milk"], rejectMayContain: true)
    #endif
    @State private var showingScanner = false
    @State private var pendingCode: String?
    @State private var persistenceError: String?
    #if INGREDIA_META_SDK
    @State private var metaAdapter: MetaGlassesAdapter?
    #endif

    var body: some View {
        NavigationStack {
            List {
                Section {
                    #if INGREDIA_GLASSES_PILOT
                    Text(AppText.meta(.pilotOnly, language: language))
                    if activeProfile?.allergenIDs.isEmpty != false {
                        Text(AppText.glassesMessage(.noProfile, language: language))
                    }
                    #else
                    #if INGREDIA_META_SDK
                    Text(AppText.meta(.testOnly, language: language))
                        .foregroundStyle(.secondary)
                    #else
                    Text(AppText.glasses(.testOnly, language: language))
                        .foregroundStyle(.secondary)
                    #endif
                    #endif
                    Text(AppText.glasses(session.status, language: language))
                        .accessibilityIdentifier("glasses.status")
                    if let message = GlassesResultMessage.failure(session.status, language: language) {
                        Text(message)
                            .accessibilityIdentifier("glasses.failureMessage")
                    }
                    if session.isScanning {
                        ProgressView()
                    }
                    if let persistenceError { Text(persistenceError) }
                }

                #if INGREDIA_META_SDK
                if let metaAdapter {
                    MetaGlassesControls(adapter: metaAdapter, language: language)
                }
                #endif

                Section {
                    #if !INGREDIA_GLASSES_PILOT
                    Button(AppText.glasses(.scanImage, language: language)) {
                        session.scanImage()
                    }
                    .accessibilityIdentifier("glasses.scanImage")
                    #endif
                    Button(AppText.glasses(.stop, language: language)) {
                        pendingCode = nil
                        stopScanning()
                        showingScanner = false
                    }
                    .accessibilityIdentifier("glasses.stop")
                    Button(AppText.glasses(.phone, language: language)) {
                        stopScanning()
                        pendingCode = nil
                        showingScanner = true
                    }
                    .accessibilityIdentifier("glasses.phone")
                }
            }
            #if INGREDIA_META_SDK
            .task {
                if metaAdapter == nil { metaAdapter = MetaGlassesAdapter(model: session) }
            }
            .onOpenURL { url in
                Task {
                    do {
                        try await MetaSDKBootstrap.handle(url)
                    } catch {
                        metaAdapter?.reportCallbackError(error)
                    }
                }
            }
            #endif
            .navigationTitle(AppText.glasses(.title, language: language))
            .sheet(isPresented: $showingScanner, onDismiss: submitPendingCode) {
                NavigationStack {
                    BarcodeScannerView(
                        onCode: { code in
                            pendingCode = code
                            showingScanner = false
                        },
                        onAvailabilityChanged: { _ in },
                        unavailableTitle: AppText.text(.cameraUnavailableTitle, language: language),
                        unavailableMessage: AppText.text(.cameraUnavailableMessage, language: language),
                        permissionDeniedMessage: AppText.text(.cameraPermissionDeniedMessage, language: language),
                        openSettingsTitle: AppText.text(.openSettings, language: language)
                    )
                    .ignoresSafeArea()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(AppText.text(.close, language: language)) {
                                pendingCode = nil
                                showingScanner = false
                                stopScanning()
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { session.product != nil },
                set: { if !$0 { session.product = nil } }
            )) {
                if let product = session.product {
                    ProductResultView(product: product, profile: activeProfile, showsAlternatives: usesRealProducts, showsGlassesSpeech: true)
                }
            }
            .onChange(of: session.product?.barcode) { _, barcode in
                if barcode != nil { persistRealProduct() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    pendingCode = nil
                    showingScanner = false
                    stopScanning()
                }
            }
            .onDisappear {
                pendingCode = nil
                showingScanner = false
                stopScanning()
            }
        }
    }

    private func stopScanning() {
        #if INGREDIA_META_SDK
        metaAdapter?.stop()
        #endif
        session.stop()
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: selectedLanguage) ?? .norwegian
    }

    private var activeProfile: UserProfile? {
        #if INGREDIA_GLASSES_PILOT
        UserProfile.activeProfile(from: profiles)
        #else
        testProfile
        #endif
    }

    private var usesRealProducts: Bool {
        #if INGREDIA_GLASSES_PILOT
        true
        #else
        false
        #endif
    }

    private func persistRealProduct() {
        #if INGREDIA_GLASSES_PILOT
        guard let product = session.product else { return }
        do {
            try GlassesProductStorage.store(product, in: modelContext)
            persistenceError = nil
        } catch {
            persistenceError = error.localizedDescription
        }
        #endif
    }

    private func submitPendingCode() {
        guard scenePhase == .active, let code = pendingCode else { return }
        pendingCode = nil
        session.scanBarcode(code)
    }
}
#endif
