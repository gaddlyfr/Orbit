import SwiftUI

/// Okienko z paska menu: wszystkie aplikacje i szybkie akcje.
struct MenuBarView: View {
    @Environment(SuiteModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    model.page = .apps
                    showMainWindow()
                } label: {
                    Label("Otwórz Orbit", systemImage: "macwindow").fontWeight(.medium)
                }
                .buttonStyle(.plain)
                Spacer()
                RefreshButton()
                Button("Zakończ", systemImage: "power") { NSApp.terminate(nil) }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                    .help("Zakończ").keyboardShortcut("q")
            }
            .padding(.bottom, 8)
            Divider()
            UpdateBanner(checker: model.updates)
            ForEach(SuiteApp.all) { app in
                AppRow(app: app, compact: true).padding(.vertical, 7)
            }
            if let error = model.checkError {
                Text(error).font(.caption).foregroundStyle(Theme.Colors.warning)
            }
            if model.updatesAvailable.count > 1 {
                Divider()
                HStack {
                    Text("Aktualizacje").foregroundStyle(.secondary)
                    Spacer()
                    UpdateAllButton()
                }
                .padding(.vertical, 9)
            }
            CrashAlertRow {
                model.page = .crashes
                showMainWindow()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 340)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(Theme.Colors.accent)
        .onAppear { model.refreshLocal() }
    }

    private func showMainWindow() {
        openWindow(id: OrbitApp.mainWindowID)
        NSApp.activate(ignoringOtherApps: true)
    }
}
