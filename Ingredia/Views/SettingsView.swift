import SwiftUI

struct SettingsView: View {
    @AppStorage(AppLanguage.storageKey) private var selectedLanguage = AppLanguage.norwegian.rawValue
    @AppStorage(AppTheme.storageKey) private var selectedTheme = AppTheme.system.rawValue

    var body: some View {
        List {
            Section(AppText.text(.language, language: language)) {
                Text(AppText.text(.languageDescription, language: language))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Picker(AppText.text(.language, language: language), selection: $selectedLanguage) {
                    ForEach(AppLanguage.allCases) { appLanguage in
                        Text(appLanguage.displayName)
                            .tag(appLanguage.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Text(AppText.text(.languageSupport, language: language))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Section(AppText.text(.appearance, language: language)) {
                Text(AppText.text(.appearanceDescription, language: language))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Picker(AppText.text(.appearance, language: language), selection: $selectedTheme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(themeTitle(theme))
                            .tag(theme.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section(AppText.text(.help, language: language)) {
                NavigationLink {
                    HelpView()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(AppText.text(.userGuide, language: language))
                            .foregroundStyle(.primary)
                        Text(AppText.text(.helpDescription, language: language))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section(AppText.text(.dataSources, language: language)) {
                Text(AppText.text(.dataSourcesDescription, language: language))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                ForEach(ProductLookupAggregator.sourceStatuses()) { status in
                    dataSourceRow(status)
                }
            }

            #if DEBUG
            KassalappTestSettings(language: language)
            #endif

            Section(AppText.text(.appInformation, language: language)) {
                settingsValueRow(
                    title: AppText.text(.version, language: language),
                    value: AppMetadata.appVersion
                )

                settingsValueRow(
                    title: AppText.text(.build, language: language),
                    value: AppMetadata.buildNumber
                )
            }
        }
        .navigationTitle(AppText.text(.settings, language: language))
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: selectedLanguage) ?? .norwegian
    }

    private func themeTitle(_ theme: AppTheme) -> String {
        switch theme {
        case .system:
            return AppText.text(.appearanceSystem, language: language)
        case .dark:
            return AppText.text(.appearanceDark, language: language)
        case .light:
            return AppText.text(.appearanceLight, language: language)
        }
    }

    private func settingsValueRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }

    private func dataSourceRow(_ status: ProductDataSourceStatus) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(status.name)
                Spacer()
                Text(
                    status.isEnabled
                    ? AppText.text(.dataSourceActive, language: language)
                    : AppText.text(.dataSourceInactive, language: language)
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(status.isEnabled ? .green : .secondary)
            }

            Text(
                status.supportsAlternativeSearch
                ? AppText.text(.dataSourceAlternativeSearchAvailable, language: language)
                : AppText.text(.dataSourceAlternativeSearchUnavailable, language: language)
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Text(AppText.text(.sourceTrust, language: language))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                SourceTrustBadge(trustLevel: status.trustLevel, language: language)
            }

            if !status.isEnabled {
                Text(AppText.text(.dataSourceInactiveDescription, language: language))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
private struct KassalappTestSettings: View {
    let language: AppLanguage

    @AppStorage(KassalappAPIKeyStore.simulateUnavailableKey) private var simulateUnavailable = false
    @State private var apiKey = ""
    @State private var hasSavedKey = false
    @State private var keychainError = false

    var body: some View {
        Section("Kassalapp") {
            if hasSavedKey {
                Label(AppText.text(.kassalappKeyStored, language: language), systemImage: "checkmark.circle")
            }

            SecureField(AppText.text(.kassalappKey, language: language), text: $apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            Button(AppText.text(.kassalappKeySave, language: language)) {
                updateKey {
                    try KassalappAPIKeyStore.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if hasSavedKey {
                Button(AppText.text(.kassalappKeyRemove, language: language), role: .destructive) {
                    updateKey {
                        try KassalappAPIKeyStore.remove()
                        simulateUnavailable = false
                    }
                }
            }

            Toggle(AppText.text(.kassalappSimulate, language: language), isOn: $simulateUnavailable)
                .disabled(!hasSavedKey)

            if keychainError {
                Text(AppText.text(.kassalappKeyError, language: language))
                    .foregroundStyle(.red)
            }
        }
        .task { updateKey {} }
    }

    private func updateKey(_ action: () throws -> Void) {
        do {
            try action()
            hasSavedKey = try KassalappAPIKeyStore.read() != nil
            apiKey = ""
            keychainError = false
        } catch {
            keychainError = true
        }
    }
}
#endif
