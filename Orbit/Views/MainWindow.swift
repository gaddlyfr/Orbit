import SwiftUI

struct MainWindow: View {
    @Environment(SuiteModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Picker("Orbit", selection: $model.page) {
                Text("Aplikacje").tag(SuiteModel.Page.apps)
                if model.crashes.unseenCount > 0 {
                    Text("Awarie (\(model.crashes.unseenCount))").tag(SuiteModel.Page.crashes)
                } else {
                    Text("Awarie").tag(SuiteModel.Page.crashes)
                }
                Text("Ustawienia").tag(SuiteModel.Page.settings)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: 350)
            .padding(.vertical, 12)
            Divider()
            ScrollView {
                switch model.page {
                case .apps:
                    VStack(alignment: .leading, spacing: 12) {
                        UpdateBanner(checker: model.updates)
                        group("Aktualizacje", model.updatesAvailable)
                        group("Zainstalowane", model.library)
                        group("Do zainstalowania", model.available)
                        if let error = model.checkError {
                            Label(error, systemImage: "exclamationmark.triangle")
                                .font(.caption).foregroundStyle(Theme.Colors.warning)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                case .crashes: CrashesPanel()
                case .settings: settings.padding(20)
                }
            }
            .id(model.page)
            if model.page == .apps {
                Divider()
                HStack(spacing: 8) {
                    RefreshButton()
                    if let checked = model.lastChecked {
                        Text("Sprawdzono \(checked.formatted(.relative(presentation: .named)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    UpdateAllButton()
                }
                .padding(.horizontal, 18)
                .frame(height: 48)
            }
        }
        .frame(minWidth: 530, minHeight: 490)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(Theme.Colors.accent)
        .onAppear { model.refreshLocal() }
    }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, _ apps: [SuiteApp]) -> some View {
        if !apps.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(title).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                    Text(verbatim: String(apps.count)).foregroundStyle(.secondary)
                }
                .font(.callout)
                .padding(.bottom, 3)
                ForEach(apps) { app in
                    if app != apps.first { Divider().padding(.leading, 50) }
                    AppRow(app: app).padding(.vertical, 8)
                }
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToggleRow("Uruchamiaj Orbit po zalogowaniu", isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            ))
            Hairline()
            ToggleRow("Aktualizuj samodzielnie aplikacje, które nie są uruchomione",
                      subtitle: "Uruchomione aplikacje aktualizują się same (pobierają nową wersję i uruchamiają się ponownie).",
                      isOn: Binding(
                          get: { model.autoUpdateApps },
                          set: { model.autoUpdateApps = $0 }
                      ))
            Hairline()
            ToggleRow("Powiadamiaj o awariach moich aplikacji",
                      subtitle: "Orbit czyta raporty awarii z ~/Library/Logs/DiagnosticReports. Nic nie wysyła — zgłoszenie na GitHubie tylko po kliknięciu.",
                      isOn: Binding(
                          get: { model.crashes.notificationsEnabled },
                          set: { model.crashes.notificationsEnabled = $0 }
                      ))
            Hairline()
            Text("Aktualizacje Orbit").font(.headline).accessibilityAddTraits(.isHeader)
            UpdateSettingsSection(checker: model.updates)
        }
    }
}

struct RefreshButton: View {
    @Environment(SuiteModel.self) private var model

    var body: some View {
        if model.isChecking {
            ProgressView().controlSize(.small).frame(width: 24, height: 24)
                .accessibilityLabel(Text("Sprawdź aktualizacje"))
        } else {
            Button("Sprawdź aktualizacje", systemImage: "arrow.clockwise") {
                Task { await model.checkReleases() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(width: 24, height: 24)
            .help("Sprawdź aktualizacje")
            .keyboardShortcut("r")
        }
    }
}

struct UpdateAllButton: View {
    @Environment(SuiteModel.self) private var model

    var body: some View {
        if model.updatesAvailable.count > 1 || model.updatingAll {
            Button("Aktualizuj wszystko") { Task { await model.updateAll() } }
                .buttonStyle(.borderedProminent)
                .tint(Theme.Colors.accent)
                .disabled(model.updatingAll || !model.updatesAvailable.contains { model.status(of: $0).canInstall })
        }
    }
}
