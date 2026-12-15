import SwiftUI

@main
struct OrbitApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = SuiteModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(model)
                .preferredColorScheme(.dark)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Window("Orbit", id: Self.mainWindowID) {
            MainWindow()
                .environment(model)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 580, height: 520)
    }
}

/// Ikona w pasku menu; przy okazji daje monitorowi awarii dostęp do `openWindow` (klik w powiadomienie otwiera okno).
private struct MenuBarLabel: View {
    let model: SuiteModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: model.updatesAvailable.isEmpty && model.crashes.unseenCount == 0
              ? "circle.hexagongrid.circle" : "circle.hexagongrid.circle.fill")
            .accessibilityLabel(Text("Orbit"))
            .onAppear { [model, openWindow] in
                model.crashes.openMainWindow = { [weak target = model] in
                    target?.page = .crashes
                    openWindow(id: OrbitApp.mainWindowID)
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !SuiteModel.isRunningTests { MoveToApplications.offerIfNeeded() }
    }
}
