import AppKit
import SwiftUI

/// Wiersz aplikacji: ikona, nazwa, wersje, stan i przyciski.
struct AppRow: View {
    @Environment(SuiteModel.self) private var model
    let app: SuiteApp
    var compact = false

    var body: some View {
        let status = model.status(of: app)
        let operation = model.operation(of: app)
        let size: CGFloat = compact ? 30 : 38
        HStack(spacing: compact ? 9 : 12) {
            icon(status)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name).fontWeight(.medium)
                    if status.isRunning {
                        Circle().fill(.green).frame(width: 6, height: 6)
                            .accessibilityLabel(Text("Działa")).help("Działa")
                    }
                    if model.crashes.unseenCount(bundleID: app.bundleID) > 0 {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(Theme.Colors.warning)
                            .accessibilityLabel(Text("Awaria"))
                            .help("Aplikacja zamknęła się nieoczekiwanie — szczegóły w panelu „Awarie” w oknie Orbit.")
                    }
                }
                if compact {
                    version(status)
                } else {
                    Text(app.tagline).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        .help(Text(app.tagline))
                }
                if case let .failed(message) = operation {
                    Text(message).font(.caption).foregroundStyle(Theme.Colors.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 2)
            if !compact { version(status).fixedSize() }
            actions(status, operation: operation)
                .controlSize(compact ? .small : .regular)
                .frame(minWidth: compact ? 74 : 92, alignment: .trailing)
        }
        .contentShape(Rectangle())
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
            Image(systemName: app.symbol).font(.title2).foregroundStyle(.secondary)
        }
    }

    private func version(_ status: AppStatus) -> some View {
        HStack(spacing: 5) {
            if let installed = status.installedVersion {
                Text(verbatim: installed).foregroundStyle(.secondary)
            }
            if status.kind == .updateAvailable {
                Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.secondary)
            }
            if status.kind == .updateAvailable || status.kind == .notInstalled,
               let latest = status.latestVersionText {
                Text(verbatim: latest)
                    .foregroundStyle(status.kind == .updateAvailable ? Theme.Colors.accentLight : Theme.Colors.textSecondary)
            }
        }
        .font(.caption.monospacedDigit())
        .accessibilityElement(children: .combine)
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
                    .buttonStyle(.bordered)
                    .disabled(!status.canInstall)
            case .updateAvailable:
                Button("Aktualizuj") { Task { await model.installOrUpdate(app) } }
                    .buttonStyle(.bordered)
                    .disabled(!status.canInstall)
            case .upToDate, .unknown:
                Button(status.isRunning ? "Zakończ" : "Uruchom") {
                    status.isRunning ? model.quit(app) : model.open(app)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}
