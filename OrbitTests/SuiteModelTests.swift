import XCTest
@testable import Orbit

final class SuiteModelTests: XCTestCase {
    struct FakeFetcher: ReleaseFetching {
        func latestRelease(repository: String) async throws -> AppRelease {
            if repository == "Flurry" { throw URLError(.notConnectedToInternet) }
            return AppRelease(version: "v2.0.0", url: URL(string: "https://github.com/gaddlyfr/\(repository)/releases/latest")!, publishedAt: nil,
                              downloadURL: URL(string: "https://github.com/gaddlyfr/\(repository)/releases/download/v2.0.0/\(repository).zip"))
        }
    }

    func testCatalogIsUnique() {
        XCTAssertEqual(Set(SuiteApp.all.map(\.bundleID)).count, SuiteApp.all.count)
        XCTAssertEqual(SuiteApp.all.map(\.name), ["Sift", "Lumen", "Period", "Flurry", "Ferry"])
    }

    func testStatusKind() {
        var status = AppStatus()
        XCTAssertEqual(status.kind, .notInstalled)
        status.installedURL = URL(fileURLWithPath: "/Applications/Sift.app")
        status.installedVersion = "1.2.0"
        XCTAssertEqual(status.kind, .unknown)
        status.latest = AppRelease(version: "v1.3.0", url: URL(string: "https://github.com")!, publishedAt: nil)
        XCTAssertEqual(status.kind, .updateAvailable)
        XCTAssertEqual(status.latestVersionText, "1.3.0")
        XCTAssertFalse(status.canInstall)
        status.installedVersion = "1.3.0"
        XCTAssertEqual(status.kind, .upToDate)
    }

    @MainActor
    func testFindsInstalledAppsAndReleases() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "OrbitApps-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let contents = dir.appending(path: "Lumen.app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = ["CFBundleIdentifier": "com.local.lumen", "CFBundleShortVersionString": "1.2.0"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: contents.appending(path: "Info.plist"))

        let model = SuiteModel(fetcher: FakeFetcher(), applicationDirectories: [dir], runningBundleIDs: { [] })
        let lumen = SuiteApp.all.first { $0.name == "Lumen" }!
        let sift = SuiteApp.all.first { $0.name == "Sift" }!
        XCTAssertEqual(model.status(of: lumen).installedVersion, "1.2.0")
        XCTAssertNil(model.status(of: sift).installedURL)
        XCTAssertEqual(model.installTarget(for: lumen).path, dir.appending(path: "Lumen.app").path)

        XCTAssertEqual(model.library.map(\.name), ["Lumen"])
        XCTAssertEqual(model.available.count, 4)
        await model.checkReleases()
        XCTAssertTrue(model.library.isEmpty)
        let grouped = model.updatesAvailable + model.library + model.available
        XCTAssertEqual(Set(grouped), Set(SuiteApp.all))
        XCTAssertEqual(grouped.count, SuiteApp.all.count)
        XCTAssertEqual(model.status(of: lumen).kind, .updateAvailable)
        XCTAssertEqual(model.updatesAvailable.map(\.name), ["Lumen"])
        XCTAssertEqual(model.status(of: sift).kind, .notInstalled)
        XCTAssertTrue(model.status(of: sift).canInstall)
        XCTAssertNotNil(model.checkError, "Flurry się nie sprawdził — komunikat o błędzie")
        XCTAssertEqual(model.installedCount, 1)
        // Lumen nie działa (atrapa) → kandydat do automatycznej aktualizacji; Sift nie jest zainstalowany → nie.
        XCTAssertEqual(model.autoUpdateCandidates.map(\.name), ["Lumen"])
    }
}
