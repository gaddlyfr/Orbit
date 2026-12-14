import SwiftUI

/// Okienko z paska menu: wszystkie aplikacje i szybkie akcje.
struct MenuBarView: View {
    @Environment(SuiteModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            AppHeader("Orbit", size: .compact) {
                if model.isChecking { ProgressView().controlSize(.small) }
            }
            UpdateBanner(checker: model.updates)
            CrashAlertRow(openWindow: showMainWindow)
            VStack(spacing: 0) {
                ForEach(SuiteApp.all) { app in
                    AppRow(app: app, showsTagline: false)
                        .padding(.horizontal, Theme.Spacing.m)
                        .padding(.vertical, 9)
                    if app != SuiteApp.all.last { Hairline().padding(.leading, 64) }
                }
            }
            .panel(padding: 0, radius: 16)

            if model.updatesAvailable.count > 1 {
                Button("Aktualizuj wszystko (\(model.updatesAvailable.count))") { Task { await model.updateAll() } }
                    .buttonStyle(.glowWide)
            }
            if let error = model.checkError {
                Text(error).font(.caption).foregroundStyle(Theme.Colors.warning)
            }
            HStack(spacing: 4) {
                Button(action: showMainWindow) {
                    Label("Otwórz Orbit", systemImage: "macwindow")
                }
                .buttonStyle(.subtle)
                Spacer()
                Button {
                    Task { await model.checkReleases() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.circleIcon)
                .help(Text("Sprawdź aktualizacje"))
                .accessibilityLabel(Text("Sprawdź aktualizacje"))
                .disabled(model.isChecking)
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .buttonStyle(.circleIcon)
                    .help(Text("Zakończ"))
                    .accessibilityLabel(Text("Zakończ"))
                    .keyboardShortcut("q")
            }
        }
        .padding(Theme.Spacing.l)
        .frame(width: 380)
        .background(AuroraBackground(radius: 280))
        .tint(Theme.Colors.accent)
        .onAppear {
            model.refreshLocal()
            model.crashes.openMainWindow = showMainWindow
        }
    }

    private func showMainWindow() {
        openWindow(id: OrbitApp.mainWindowID)
        NSApp.activate(ignoringOtherApps: true)
    }
}
