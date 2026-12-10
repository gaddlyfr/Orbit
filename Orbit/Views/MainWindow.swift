import SwiftUI

/// Główne okno: karty aplikacji z opisami i ustawienia hubu.
struct MainWindow: View {
    @Environment(SuiteModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "circle.hexagongrid.circle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Theme.accentGradient)
                    VStack(alignment: .leading) {
                        Text("Orbit").font(.largeTitle.weight(.bold)).foregroundStyle(Theme.Colors.textPrimary)
                        Text("Wszystkie moje aplikacje w jednym miejscu").foregroundStyle(Theme.Colors.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Button {
                            Task { await model.checkReleases() }
                        } label: {
                            Label("Sprawdź aktualizacje", systemImage: "arrow.clockwise")
                        }
                        .disabled(model.isChecking)
                        if let checked = model.lastChecked {
                            Text("Sprawdzono \(checked.formatted(.relative(presentation: .named)))")
                                .font(.caption)
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                    }
                }

                UpdateBanner(checker: model.updates)

                HStack {
                    Text("Zainstalowane: \(model.installedCount) z \(SuiteApp.all.count)")
                        .font(.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Spacer()
                    if !model.updatesAvailable.isEmpty {
                        Button("Aktualizuj wszystko (\(model.updatesAvailable.count))") { Task { await model.updateAll() } }
                            .buttonStyle(.borderedProminent)
                    }
                }

                VStack(spacing: Theme.Spacing.s) {
                    ForEach(SuiteApp.all) { app in
                        AppRow(app: app).card()
                    }
                }

                if let error = model.checkError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(Theme.Colors.warning)
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    Label("Ustawienia", systemImage: "gearshape").font(.headline)
                    Toggle("Uruchamiaj Orbit po zalogowaniu", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    ))
                    Toggle("Aktualizuj samodzielnie aplikacje, które nie są uruchomione", isOn: Binding(
                        get: { model.autoUpdateApps },
                        set: { model.autoUpdateApps = $0 }
                    ))
                    Text("Uruchomione aplikacje aktualizują się same (pobierają nową wersję i uruchamiają się ponownie).")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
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
        .background(Theme.Colors.background)
        .tint(Theme.Colors.accent)
        .onAppear { model.refreshLocal() }
    }
}
