import SwiftUI

/// Główne okno: lista aplikacji z wersjami i ustawienia hubu.
struct MainWindow: View {
    @Environment(SuiteModel.self) private var model

    @State private var choosingColors = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                AppHeader("Orbit", subtitle: "Wszystkie moje aplikacje w jednym miejscu") {
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 8) {
                            Button("Kolory aplikacji", systemImage: "paintpalette") { choosingColors.toggle() }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.subtle)
                                .help("Kolory aplikacji")
                                .popover(isPresented: $choosingColors) { AccentPicker() }
                            Button {
                                Task { await model.checkReleases() }
                            } label: {
                                ViewThatFits(in: .horizontal) {
                                    Label("Sprawdź aktualizacje", systemImage: "arrow.clockwise").fixedSize()
                                    Image(systemName: "arrow.clockwise")
                                }
                            }
                            .buttonStyle(.subtle)
                            .help("Sprawdź aktualizacje")
                            .accessibilityLabel(Text("Sprawdź aktualizacje"))
                            .keyboardShortcut("r")
                            .disabled(model.isChecking)
                        }
                        if let checked = model.lastChecked {
                            Text("Sprawdzono \(checked.formatted(.relative(presentation: .named)))")
                                .font(.caption)
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                    }
                }

                UpdateBanner(checker: model.updates)

                VStack(spacing: 0) {
                    HStack {
                        Text("Zainstalowane: \(model.installedCount) z \(SuiteApp.all.count)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Spacer()
                        if model.isChecking {
                            ProgressView().controlSize(.small)
                        }
                        if !model.updatesAvailable.isEmpty {
                            Button("Aktualizuj wszystko (\(model.updatesAvailable.count))") { Task { await model.updateAll() } }
                                .buttonStyle(.glow)
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.vertical, Theme.Spacing.m)
                    Hairline()
                    ForEach(SuiteApp.all) { app in
                        AppRow(app: app)
                            .padding(.horizontal, Theme.Spacing.l)
                            .padding(.vertical, Theme.Spacing.m)
                        if app != SuiteApp.all.last { Hairline().padding(.leading, 76) }
                    }
                }
                .panel(padding: 0)

                if let error = model.checkError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(Theme.Colors.warning)
                }

                CrashesPanel()

                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    PanelHeader("Ustawienia", symbol: "gearshape")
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
                    UpdateSettingsSection(checker: model.updates)
                    Text("Orbit sprawdza wersje na GitHubie co 6 godzin. Przy każdej instalacji pobiera paczkę z wydania, sprawdza podpis, wersję i identyfikator aplikacji, a starą wersję przenosi do Kosza.")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .card()
            }
            .padding(Theme.Spacing.xl)
        }
        .frame(minWidth: 560, minHeight: 600)
        .background(AuroraBackground())
        .tint(Theme.Colors.accent)
        .onAppear { model.refreshLocal() }
    }
}
