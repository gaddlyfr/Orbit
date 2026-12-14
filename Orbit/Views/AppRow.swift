import AppKit
import SwiftUI

/// Wiersz aplikacji: ikona, nazwa, wersje, stan i przyciski.
struct AppRow: View {
    @Environment(SuiteModel.self) private var model
    let app: SuiteApp
    var showsTagline = true

    var body: some View {
        let status = model.status(of: app)
        let operation = model.operation(of: app)
        HStack(spacing: Theme.Spacing.m) {
            icon(status)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(app.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    if status.isRunning {
                        StatusPill("Działa", tone: .success)
                    }
                    if model.crashes.unseenCount(bundleID: app.bundleID) > 0 {
                        StatusPill("Awaria", tone: .warning)
                            .help(Text("Aplikacja zamknęła się nieoczekiwanie — szczegóły w panelu „Awarie” w oknie Orbit."))
                    }
                }
                if showsTagline {
                    Text(app.tagline).font(.caption).foregroundStyle(Theme.Colors.textSecondary).lineLimit(1)
                }
                Text(versionText(status))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(status.kind == .updateAvailable ? Theme.Colors.accentLight : Theme.Colors.textSecondary)
                if case let .failed(message) = operation {
                    Text(message).font(.caption).foregroundStyle(Theme.Colors.error).lineLimit(2)
                }
            }
            Spacer(minLength: Theme.Spacing.s)
            actions(status, operation: operation)
        }
        .contextMenu {
            if status.installedURL != nil {
                Button(status.isRunning ? "Zakończ" : "Uruchom") { status.isRunning ? model.quit(app) : model.open(app) }
                Button("Pokaż w Finderze") { model.revealInFinder(app) }
            }
            Button("Strona wydania na GitHubie") { model.openReleasePage(app) }
        }
    }

    @ViewBuilder
    private func icon(_ status: AppStatus) -> some View {
        if let url = status.installedURL {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
        } else {
            IconTile(symbol: app.symbol, size: 40)
        }
    }

    private func versionText(_ status: AppStatus) -> String {
        switch status.kind {
        case .notInstalled:
            return status.latestVersionText.map { String(localized: "Nie zainstalowano · najnowsza \($0)") } ?? String(localized: "Nie zainstalowano")
        case .updateAvailable:
            return String(localized: "\(status.installedVersion ?? "?") → \(status.latestVersionText ?? "?")")
        case .upToDate:
            return String(localized: "\(status.installedVersion ?? "?") · aktualna")
        case .unknown:
            return status.installedVersion.map { String(localized: "Wersja \($0)") } ?? ""
        }
    }

    @ViewBuilder
    private func actions(_ status: AppStatus, operation: UpdateInstaller.State) -> some View {
        if !operation.isIdleOrFailed {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(operation.title).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
        } else {
            switch status.kind {
            case .notInstalled:
                Button("Zainstaluj") { Task { await model.installOrUpdate(app) } }
                    .buttonStyle(.glow)
                    .disabled(!status.canInstall)
            case .updateAvailable:
                Button("Aktualizuj") { Task { await model.installOrUpdate(app) } }
                    .buttonStyle(.glow)
                    .disabled(!status.canInstall)
            case .upToDate, .unknown:
                Button(status.isRunning ? "Zakończ" : "Uruchom") {
                    status.isRunning ? model.quit(app) : model.open(app)
                }
                .buttonStyle(.subtle)
            }
        }
    }
}
