import XCTest
@testable import Orbit

final class CrashReportTests: XCTestCase {
    /// Syntetyczny raport `.ips` w formacie macOS: nagłówek JSON w pierwszej linii, treść JSON dalej.
    static func ips(app: String = "Ferry", bundleID: String = "com.local.ferry", version: String = "2.0.1",
                    incident: String = UUID().uuidString, timestamp: String = "2026-12-12 15:17:44.00 +0100",
                    bugType: String = "309", ownOffset: Int = 1_107_764, asi: [String: [String]]? = nil,
                    development: Bool = false) -> Data {
        let header: [String: Any] = [
            "app_name": app, "timestamp": timestamp, "app_version": version, "build_version": "30",
            "bundleID": bundleID, "bug_type": bugType, "os_version": "macOS 27.2.1 (26B131)", "incident_id": incident,
        ]
        var images: [[String: Any]] = [
            ["name": app, "CFBundleIdentifier": bundleID, "arch": "arm64", "base": 4_335_796_224,
             "uuid": "cb413f48-5998-3a8a-8111-9b2244d67b5d", "path": "/Applications/\(app).app/Contents/MacOS/\(app)"],
            ["name": "SwiftUI", "CFBundleIdentifier": "com.apple.SwiftUI", "arch": "arm64e", "base": 6_777_372_672],
        ]
        if development { images.append(["name": "libXCTestBundleInject.dylib", "base": 1]) }
        var body: [String: Any] = [
            "procName": app,
            "bundleInfo": ["CFBundleIdentifier": bundleID, "CFBundleShortVersionString": version],
            "osVersion": ["train": "macOS 27.2.1", "build": "26B131"],
            "modelCode": "MacBookAir10,1",
            "exception": ["type": "EXC_BREAKPOINT", "signal": "SIGTRAP"],
            "termination": ["indicator": "Trace/BPT trap: 5", "namespace": "SIGNAL"],
            "faultingThread": 0,
            "usedImages": images,
            "threads": [
                ["triggered": true, "queue": "com.apple.main-thread", "frames": [
                    ["imageOffset": ownOffset, "imageIndex": 0],
                    ["imageOffset": 296_736, "imageIndex": 0],
                    ["imageOffset": 14_925_828, "symbol": "ScrollView.init(_:showsIndicators:content:)", "symbolLocation": 304, "imageIndex": 1],
                ]],
                ["name": "com.apple.NSEventThread", "frames": []],
            ],
        ]
        if let asi { body["asi"] = asi }
        let headerData = try! JSONSerialization.data(withJSONObject: header)
        let bodyData = try! JSONSerialization.data(withJSONObject: body, options: .prettyPrinted)
        return headerData + Data("\n".utf8) + bodyData
    }

    let fileURL = URL(fileURLWithPath: "/Users/kto/Library/Logs/DiagnosticReports/Ferry-2026-12-12-151744.ips")

    func testParsesCrashReport() throws {
        let report = try XCTUnwrap(CrashReport.parse(Self.ips(incident: "ABC"), fileURL: fileURL))
        XCTAssertEqual(report.id, "ABC")
        XCTAssertEqual(report.appName, "Ferry")
        XCTAssertEqual(report.bundleID, "com.local.ferry")
        XCTAssertEqual(report.appVersion, "2.0.1")
        XCTAssertEqual(report.build, "30")
        XCTAssertEqual(report.osVersion, "macOS 27.2.1 (26B131)")
        XCTAssertEqual(report.reason, "EXC_BREAKPOINT (SIGTRAP)")
        XCTAssertEqual(report.termination, "Trace/BPT trap: 5")
        XCTAssertEqual(report.crashedQueue, "com.apple.main-thread")
        XCTAssertEqual(report.frames.count, 3)
        XCTAssertEqual(report.frames.map(\.isOwnCode), [true, true, false])
        XCTAssertEqual(report.topOwnFrame, "Ferry + 0x10e734")
        XCTAssertEqual(report.binaryUUID, "CB413F48-5998-3A8A-8111-9B2244D67B5D")
        XCTAssertEqual(report.binaryBase, 4_335_796_224)
        XCTAssertFalse(report.isDevelopmentBuild)
        XCTAssertEqual(report.date, CrashReport.parseDate("2026-12-12 14:17:44 +0000"))
    }

    func testIgnoresOtherReportTypesAndGarbage() {
        XCTAssertNil(CrashReport.parse(Self.ips(bugType: "288"), fileURL: fileURL), "zawieszenie to nie awaria")
        XCTAssertNil(CrashReport.parse(Data("nie json".utf8), fileURL: fileURL))
        XCTAssertNil(CrashReport.parse(Data(), fileURL: fileURL))
    }

    func testRecognizesDevelopmentBuildsAndSwiftMessages() throws {
        XCTAssertTrue(try XCTUnwrap(CrashReport.parse(Self.ips(development: true), fileURL: fileURL)).isDevelopmentBuild)
        let report = try XCTUnwrap(CrashReport.parse(
            Self.ips(asi: ["libswiftCore.dylib": ["Fatal error: Index out of range"]]), fileURL: fileURL))
        XCTAssertEqual(report.messages, ["Fatal error: Index out of range"])
        XCTAssertTrue(report.diagnostics().contains("- Komunikat: Fatal error: Index out of range"))
    }

    func testSignatureGroupsSameCrash() throws {
        let a = try XCTUnwrap(CrashReport.parse(Self.ips(), fileURL: fileURL))
        let b = try XCTUnwrap(CrashReport.parse(Self.ips(timestamp: "2026-12-13 10:00:00.00 +0100"), fileURL: fileURL))
        let otherPlace = try XCTUnwrap(CrashReport.parse(Self.ips(ownOffset: 42), fileURL: fileURL))
        let otherVersion = try XCTUnwrap(CrashReport.parse(Self.ips(version: "2.1.0"), fileURL: fileURL))
        XCTAssertEqual(a.signature, b.signature)
        XCTAssertNotEqual(a.signature, otherPlace.signature)
        XCTAssertNotEqual(a.signature, otherVersion.signature)
    }

    func testDiagnosticsHideHomeAndUseSymbols() throws {
        let report = try XCTUnwrap(CrashReport.parse(Self.ips(), fileURL: fileURL))
        let text = report.diagnostics(symbols: [1_107_764: "Foo.bar() (Foo.swift:12)"], homeDirectory: "/Users/kto")
        XCTAssertFalse(text.contains("/Users/kto"))
        XCTAssertTrue(text.contains("`~/Library/Logs/DiagnosticReports/Ferry-2026-12-12-151744.ips`"))
        XCTAssertTrue(text.contains("Foo.bar() (Foo.swift:12)"))
        XCTAssertTrue(text.contains("Ferry + 0x48720"), "ramka bez symbolu zostaje jako przesunięcie")
        XCTAssertTrue(text.contains("ScrollView.init(_:showsIndicators:content:) + 304"))
        XCTAssertTrue(text.contains("- Wyjątek: EXC_BREAKPOINT (SIGTRAP) — Trace/BPT trap: 5"))
    }

    func testIssueURL() throws {
        let report = try XCTUnwrap(CrashReport.parse(Self.ips(), fileURL: fileURL))
        let url = try XCTUnwrap(report.issueURL(repository: "Ferry", diagnostics: String(repeating: "x", count: 9000)))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(url.absoluteString.hasPrefix("https://github.com/gaddlyfr/Ferry/issues/new?"))
        XCTAssertEqual(items.first { $0.name == "title" }?.value, "Awaria 2.0.1: EXC_BREAKPOINT (SIGTRAP)")
        XCTAssertEqual(items.first { $0.name == "body" }?.value?.count, 5000)
    }

    func testCleansAtosOutput() {
        XCTAssertEqual(Symbolicator.cleanAtosLine("closure #1 in Foo.bar() (in Ferry) (Foo.swift:12)", binaryName: "Ferry"),
                       "closure #1 in Foo.bar() (Foo.swift:12)")
    }
}

@MainActor
final class CrashMonitorTests: XCTestCase {
    var directory: URL!
    var defaults: UserDefaults!
    let suite = "CrashMonitorTests"

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "OrbitCrashes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        defaults.removePersistentDomain(forName: suite)
    }

    func write(_ name: String, _ data: Data) throws {
        try data.write(to: directory.appending(path: name))
    }

    func testScansGroupsAndTracksSeen() async throws {
        let now = try XCTUnwrap(CrashReport.parseDate("2026-12-14 12:00:00 +0000"))
        // Monitor „działa od” 13 grudnia: awaria z 12 grudnia jest stara, dwie z 14 — nowe.
        defaults.set(try XCTUnwrap(CrashReport.parseDate("2026-12-13 00:00:00 +0000")), forKey: "crashWatchSince")
        try write("Ferry-1.ips", CrashReportTests.ips(incident: "old", timestamp: "2026-12-12 10:00:00.00 +0000"))
        try write("Ferry-2.ips", CrashReportTests.ips(incident: "new1", timestamp: "2026-12-14 10:00:00.00 +0000"))
        try write("Ferry-3.ips", CrashReportTests.ips(incident: "new2", timestamp: "2026-12-14 11:00:00.00 +0000"))
        try write("Ferry-4.ips", CrashReportTests.ips(incident: "test", timestamp: "2026-12-14 11:00:00.00 +0000", development: true))
        try write("Ferry-5.ips", CrashReportTests.ips(incident: "ancient", timestamp: "2026-10-01 10:00:00.00 +0000"))
        try write("Sift-1.ips", CrashReportTests.ips(app: "Sift", bundleID: "com.local.sift", incident: "sift",
                                                     timestamp: "2026-12-14 09:00:00.00 +0000", ownOffset: 7))
        try write("Safari-1.ips", CrashReportTests.ips(app: "Safari", bundleID: "com.apple.Safari", incident: "safari"))
        try write("Ferry-6.txt", Data("x".utf8))

        let monitor = CrashMonitor(directories: [directory], defaults: defaults, now: { now })
        await monitor.scan()

        XCTAssertEqual(monitor.reports.map(\.id), ["new2", "new1", "sift", "old"], "bez testów, obcych aplikacji i starszych niż 30 dni")
        XCTAssertEqual(monitor.groups.map(\.count), [3, 1])
        XCTAssertEqual(monitor.groups.first?.unseenCount, 2)
        XCTAssertEqual(monitor.unseenCount(bundleID: "com.local.ferry"), 2)
        XCTAssertEqual(monitor.unseenCount, 3)

        monitor.markSeen(try XCTUnwrap(monitor.groups.first))
        XCTAssertEqual(monitor.unseenCount(bundleID: "com.local.ferry"), 0)
        XCTAssertEqual(monitor.unseenCount, 1)

        let reopened = CrashMonitor(directories: [directory], defaults: defaults, now: { now })
        await reopened.scan()
        XCTAssertEqual(reopened.unseenCount, 1, "przejrzane awarie zapamiętane między uruchomieniami")
        reopened.markAllSeen()
        XCTAssertEqual(reopened.unseenCount, 0)
    }

    func testFirstLaunchTreatsExistingCrashesAsSeen() async throws {
        try write("Ferry-1.ips", CrashReportTests.ips(incident: "a", timestamp: "2026-12-14 10:00:00.00 +0000"))
        let now = try XCTUnwrap(CrashReport.parseDate("2026-12-14 12:00:00 +0000"))
        let monitor = CrashMonitor(directories: [directory], defaults: defaults, now: { now })
        await monitor.scan()
        XCTAssertEqual(monitor.reports.count, 1)
        XCTAssertEqual(monitor.unseenCount, 0)
    }
}
