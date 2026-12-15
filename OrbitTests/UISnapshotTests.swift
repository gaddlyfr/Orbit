import AppKit
import GaddlyUI
import SwiftUI
import XCTest
@testable import Orbit

/// Zrzuty ekranów interfejsu do PNG — do przeglądania wyglądu bez klikania po aplikacji.
/// Uruchamiane tylko na żądanie: `TEST_RUNNER_UI_SNAPSHOT_DIR=/ścieżka xcodebuild test -only-testing:OrbitTests/UISnapshotTests`.
@MainActor
final class UISnapshotTests: XCTestCase {
    struct Fetcher: ReleaseFetching {
        func latestRelease(repository: String) async throws -> AppRelease {
            let versions = ["Sift": "9.0.0", "Lumen": "1.0.0", "Period": "1.0.0", "Flurry": "1.0.0", "Ferry": "9.0.0"]
            return AppRelease(version: versions[repository] ?? "1.0.0",
                              url: URL(string: "https://github.com/gaddlyfr/\(repository)")!, publishedAt: nil,
                              downloadURL: URL(string: "https://github.com/gaddlyfr/\(repository)/a.zip"))
        }
    }

    func testSnapshots() async throws {
        guard let dir = ProcessInfo.processInfo.environment["UI_SNAPSHOT_DIR"] else {
            throw XCTSkip("Ustaw TEST_RUNNER_UI_SNAPSHOT_DIR, żeby zrobić zrzuty.")
        }
        // Przykładowe awarie: Ferry 2× ta sama (jedna nowa), Sift raz z komunikatem Swifta (przejrzana).
        let crashDir = FileManager.default.temporaryDirectory.appending(path: "OrbitSnapshotCrashes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: crashDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: crashDir) }
        let stamp: (Double) -> String = { hoursAgo in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SS Z"
            return formatter.string(from: Date().addingTimeInterval(-hoursAgo * 3600))
        }
        try CrashReportTests.ips(timestamp: stamp(0.2)).write(to: crashDir.appending(path: "Ferry-1.ips"))
        try CrashReportTests.ips(timestamp: stamp(30)).write(to: crashDir.appending(path: "Ferry-2.ips"))
        try CrashReportTests.ips(app: "Sift", bundleID: "com.local.sift", version: "1.4.0", incident: "sift",
                                 timestamp: stamp(80), ownOffset: 4242,
                                 asi: ["libswiftCore.dylib": ["Fatal error: Index out of range"]])
            .write(to: crashDir.appending(path: "Sift-1.ips"))
        let defaults = UserDefaults(suiteName: "OrbitSnapshot")!
        defaults.removePersistentDomain(forName: "OrbitSnapshot")
        defaults.set(Date().addingTimeInterval(-100 * 3600), forKey: "crashWatchSince")
        defaults.set(["sift"], forKey: "seenCrashIDs")
        let crashes = CrashMonitor(directories: [crashDir], defaults: defaults)
        await crashes.scan()

        let model = SuiteModel(fetcher: Fetcher(), applicationDirectories: [URL(fileURLWithPath: "/Applications")],
                               runningBundleIDs: { ["com.local.lumen"] }, crashes: crashes)
        await model.checkReleases()
        try Snapshot.render(MainWindow().environment(model), width: 620, height: 1400, to: dir, name: "orbit-main")
        try Snapshot.render(MainWindow().environment(model), width: 620, height: 720, to: dir, name: "orbit-default")
        try Snapshot.render(MainWindow().environment(model), width: 560, height: 600, to: dir, name: "orbit-minimum")
        let colors = AccentStore(file: nil)
        try colors.set(.white, for: "com.local.orbit")
        try colors.set(.mint, for: "com.local.ferry")
        try colors.set(.custom(0xE54788), for: "com.local.sift")
        try Snapshot.render(AccentPicker(store: colors), width: 460, to: dir, name: "orbit-colors")
        try AccentStore.shared.set(.white, for: "com.local.orbit")
        defer { try? AccentStore.shared.set(.violet, for: "com.local.orbit") }
        try Snapshot.render(MainWindow().environment(model), width: 620, height: 720, to: dir, name: "orbit-white")
        try AccentStore.shared.set(.violet, for: "com.local.orbit")
        try Snapshot.render(MenuBarView().environment(model), width: 380, to: dir, name: "orbit-menu")
    }
}

/// Renderuje widok SwiftUI w ukrytym oknie (ciemny wygląd) i zapisuje PNG w skali 2×.
@MainActor
enum Snapshot {
    static func render<V: View>(_ view: V, width: CGFloat, height: CGFloat? = nil, to dir: String, name: String) throws {
        let language = ProcessInfo.processInfo.environment["UI_SNAPSHOT_LANGUAGE"]
        let root = view.environment(\.locale, language.map { Locale(identifier: $0) } ?? .current)
            .environment(\.colorScheme, .dark).preferredColorScheme(.dark)
        let host = NSHostingView(rootView: root)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = CGRect(x: 0, y: 0, width: width, height: height ?? 100)
        if height == nil {
            host.layoutSubtreeIfNeeded()
            host.frame.size.height = max(100, host.fittingSize.height)
        }
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = .black
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let scale: CGFloat = 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * scale), pixelsHigh: Int(host.bounds.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        let url = URL(fileURLWithPath: dir).appending(path: name + ".png")
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }
}
