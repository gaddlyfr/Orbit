import SwiftUI

/// Okienko z paska menu: wszystkie aplikacje i szybkie akcje.
struct MenuBarView: View {
    @Environment(SuiteModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "circle.hexagongrid.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.accentGradient)
                Text("Orbit").font(.title3.weight(.bold)).foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                if model.isChecking { ProgressView().controlSize(.small) }
            }
            UpdateBanner(checker: model.updates)
            VStack(spacing: 0) {
                ForEach(SuiteApp.all) { app in
                    AppRow(app: app, showsTagline: false)
                    if app != SuiteApp.all.last { Divider().overlay(Theme.Colors.border) }
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.Colors.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.Colors.border))

            if model.updatesAvailable.count > 1 {
                Button("Aktualizuj wszystko (\(model.updatesAvailable.count))") { Task { await model.updateAll() } }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
            }
            if let error = model.checkError {
                Text(error).font(.caption).foregroundStyle(Theme.Colors.warning)
            }
            HStack {
                Button {
                    openWindow(id: OrbitApp.mainWindowID)
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label("Otwórz Orbit", systemImage: "macwindow")
                }
                Button {
                    Task { await model.checkReleases() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(Text("Sprawdź aktualizacje"))
                .disabled(model.isChecking)
                Spacer()
                Button("Zakończ") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.Colors.textSecondary)
        }
        .padding(Theme.Spacing.l)
        .frame(width: 380)
        .background(Theme.Colors.background)
        .tint(Theme.Colors.accent)
        .onAppear { model.refreshLocal() }
    }
}
