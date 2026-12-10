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
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    if status.isRunning {
                        Circle().fill(Color.green).frame(width: 7, height: 7)
                            .help(Text("Działa"))
                            .accessibilityLabel(Text("Działa"))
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
        .padding(.vertical, 6)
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
            RoundedRectangle(cornerRadius: 9)
                .fill(Theme.Colors.elevated)
                .overlay(Image(systemName: app.symbol).foregroundStyle(Theme.accentGradient))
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
                    .buttonStyle(.borderedProminent)
                    .disabled(!status.canInstall)
            case .updateAvailable:
                Button("Aktualizuj") { Task { await model.installOrUpdate(app) } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!status.canInstall)
            case .upToDate, .unknown:
                Button(status.isRunning ? "Zakończ" : "Uruchom") {
                    status.isRunning ? model.quit(app) : model.open(app)
                }
            }
        }
    }
}
