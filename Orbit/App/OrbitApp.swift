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
            Image(systemName: model.updatesAvailable.isEmpty ? "circle.hexagongrid.circle" : "circle.hexagongrid.circle.fill")
                .accessibilityLabel(Text("Orbit"))
        }
        .menuBarExtraStyle(.window)

        Window("Orbit", id: Self.mainWindowID) {
            MainWindow()
                .environment(model)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 620, height: 720)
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
