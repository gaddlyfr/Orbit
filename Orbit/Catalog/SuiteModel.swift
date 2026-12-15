import AppKit
import Observation
import ServiceManagement

/// Aplikacja z zestawu.
struct SuiteApp: Identifiable, Hashable, Sendable {
    var id: String { bundleID }
    let name: String
    let bundleID: String
    let repository: String
    let tagline: String
    let symbol: String

    static let all: [SuiteApp] = [
        SuiteApp(name: "Sift", bundleID: "com.local.sift", repository: "Sift",
                 tagline: String(localized: "Sprzątanie i optymalizacja Maca"), symbol: "sparkles"),
        SuiteApp(name: "Lumen", bundleID: "com.local.lumen", repository: "Lumen",
                 tagline: String(localized: "Żywa tapeta i wygaszacz ekranu"), symbol: "sparkles.rectangle.stack"),
        SuiteApp(name: "Period", bundleID: "com.local.period", repository: "Period",
                 tagline: String(localized: "Plan lekcji i zastępstwa z Librusa"), symbol: "bell.fill"),
        SuiteApp(name: "Flurry", bundleID: "com.local.flurry", repository: "Flurry",
                 tagline: String(localized: "Pogoda jako śnieg i deszcz na ekranie"), symbol: "snowflake"),
        SuiteApp(name: "Ferry", bundleID: "com.local.ferry", repository: "Ferry",
                 tagline: String(localized: "Pliki i schowek między Makiem a Windowsem"), symbol: "arrow.left.arrow.right.circle"),
    ]
}

/// Stan jednej aplikacji na tym Macu.
struct AppStatus: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case notInstalled, upToDate, updateAvailable, unknown }

    var installedURL: URL?
    var installedVersion: String?
    var latest: AppRelease?
    var isRunning = false

    var kind: Kind {
        guard installedURL != nil else { return .notInstalled }
        guard let latest, let installedVersion else { return .unknown }
        return VersionComparator.isNewer(latest.version, than: installedVersion) ? .updateAvailable : .upToDate
    }

    var latestVersionText: String? {
        latest.map { $0.version.hasPrefix("v") ? String($0.version.dropFirst()) : $0.version }
    }

    var canInstall: Bool { latest?.downloadURL != nil }
}

/// Hub: wersje zainstalowane i najnowsze, instalacja, aktualizacja, uruchamianie i zamykanie aplikacji.
@Observable
@MainActor
final class SuiteModel {
    enum Page { case apps, crashes, settings }
    var page: Page = .apps
    var library: [SuiteApp] {
        SuiteApp.all.filter { status(of: $0).kind != .updateAvailable && status(of: $0).installedURL != nil }
    }
    var available: [SuiteApp] { SuiteApp.all.filter { status(of: $0).installedURL == nil } }

    private(set) var updatingAll = false
    private(set) var statuses: [String: AppStatus] = [:]
    private(set) var operations: [String: UpdateInstaller.State] = [:]
    private(set) var isChecking = false
    private(set) var lastChecked: Date?
    private(set) var checkError: String?
    var launchAtLogin = SMAppService.mainApp.status == .enabled
    /// Aktualizuj samodzielnie aplikacje, które nie są uruchomione (uruchomione aktualizują się same).
    var autoUpdateApps: Bool {
        didSet {
            UserDefaults.standard.set(autoUpdateApps, forKey: "autoUpdateApps")
            if autoUpdateApps { Task { await autoUpdate() } }
        }
    }
    let updates = UpdateChecker(repository: "Orbit")
    let crashes: CrashMonitor

    @ObservationIgnored private let fetcher: ReleaseFetching
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let applicationDirectories: [URL]
    @ObservationIgnored private let runningBundleIDs: () -> Set<String>

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    init(fetcher: ReleaseFetching = GitHubReleaseFetcher(),
         applicationDirectories: [URL] = [URL(fileURLWithPath: "/Applications"),
                                          FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")],
         runningBundleIDs: @escaping () -> Set<String> = { Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) },
         crashes: CrashMonitor? = nil) {
        self.runningBundleIDs = runningBundleIDs
        // W testach monitor awarii nie czyta prawdziwych raportów ani ustawień Orbit.
        self.crashes = crashes ?? (Self.isRunningTests
            ? CrashMonitor(directories: [], defaults: UserDefaults(suiteName: "com.local.orbit.tests") ?? .standard)
            : CrashMonitor())
        self.fetcher = fetcher
        self.applicationDirectories = applicationDirectories
        autoUpdateApps = UserDefaults.standard.object(forKey: "autoUpdateApps") as? Bool ?? true
        refreshLocal()
        guard !Self.isRunningTests else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshLocal() }
            })
        }
        let timer = Timer(timeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.checkReleases() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        updates.startAutomaticChecks()
        self.crashes.start()
        Task { await checkReleases() }
    }

    func status(of app: SuiteApp) -> AppStatus { statuses[app.id] ?? AppStatus() }
    func operation(of app: SuiteApp) -> UpdateInstaller.State { operations[app.id] ?? .idle }

    var updatesAvailable: [SuiteApp] { SuiteApp.all.filter { status(of: $0).kind == .updateAvailable } }
    var installedCount: Int { SuiteApp.all.filter { status(of: $0).installedURL != nil }.count }

    // MARK: Odświeżanie

    /// Zainstalowane wersje i to, czy aplikacje działają (bez sieci).
    func refreshLocal() {
        let running = runningBundleIDs()
        for app in SuiteApp.all {
            var status = statuses[app.id] ?? AppStatus()
            status.installedURL = locate(app)
            status.installedVersion = status.installedURL.flatMap { BundleInfo(appURL: $0)?.version }
            status.isRunning = running.contains(app.bundleID)
            statuses[app.id] = status
        }
    }

    /// Najpierw miejsce znane systemowi, potem /Applications i ~/Applications.
    func locate(_ app: SuiteApp) -> URL? {
        for directory in applicationDirectories {
            let url = directory.appending(path: app.name + ".app")
            if BundleInfo(appURL: url)?.bundleID == app.bundleID { return url }
        }
        if !Self.isRunningTests, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID),
           !url.path.contains("/Build/Products/"), !url.path.contains("/build/") {
            return url
        }
        return nil
    }

    func checkReleases() async {
        isChecking = true
        defer { isChecking = false }
        var failed = false
        await withTaskGroup(of: (String, AppRelease?).self) { group in
            for app in SuiteApp.all {
                let fetcher = fetcher
                group.addTask { (app.id, try? await fetcher.latestRelease(repository: app.repository)) }
            }
            for await (id, release) in group {
                if let release { statuses[id, default: AppStatus()].latest = release } else { failed = true }
            }
        }
        checkError = failed ? String(localized: "Nie udało się sprawdzić wszystkich aplikacji. Sprawdź połączenie z internetem.") : nil
        lastChecked = Date()
        refreshLocal()
        await autoUpdate()
    }

    /// Zainstalowane, nieuruchomione aplikacje z nowszą wersją — do aktualizacji bez pytania.
    var autoUpdateCandidates: [SuiteApp] {
        updatesAvailable.filter { !status(of: $0).isRunning && status(of: $0).canInstall && operation(of: $0) == .idle }
    }

    private func autoUpdate() async {
        guard autoUpdateApps, !Self.isRunningTests else { return }
        for app in autoUpdateCandidates {
            await installOrUpdate(app)
        }
    }

    // MARK: Akcje

    /// Gdzie zainstalować: tam, gdzie już jest, albo /Applications (gdy brak uprawnień — ~/Applications).
    func installTarget(for app: SuiteApp) -> URL {
        if let existing = status(of: app).installedURL { return UpdateInstaller.installTarget(for: existing) }
        let system = applicationDirectories[0]
        if FileManager.default.isWritableFile(atPath: system.path) { return system.appending(path: app.name + ".app") }
        let user = applicationDirectories.count > 1 ? applicationDirectories[1] : system
        try? FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        return user.appending(path: app.name + ".app")
    }

    /// Instaluje albo aktualizuje: zamyka działającą aplikację, podmienia ją i uruchamia ponownie.
    func installOrUpdate(_ app: SuiteApp) async {
        let current = status(of: app)
        guard let release = current.latest, let zip = release.downloadURL, operation(of: app).isIdleOrFailed else { return }
        let wasRunning = current.isRunning
        let isNew = current.installedURL == nil
        operations[app.id] = .downloading
        do {
            if wasRunning { await quitAndWait(app) }
            let target = installTarget(for: app)
            let installed = try await UpdateInstaller.install(from: zip, expectedVersion: release.version, bundleID: app.bundleID,
                                                              target: target) { [weak self] state in
                Task { @MainActor in self?.operations[app.id] = state }
            }
            operations[app.id] = .idle
            refreshLocal()
            if wasRunning || isNew { open(app, at: installed) }
        } catch {
            operations[app.id] = .failed(error.localizedDescription)
            refreshLocal()
        }
    }

    func updateAll() async {
        guard !updatingAll else { return }
        updatingAll = true
        defer { updatingAll = false }
        for app in updatesAvailable where status(of: app).canInstall {
            await installOrUpdate(app)
        }
    }

    func open(_ app: SuiteApp, at url: URL? = nil) {
        guard let url = url ?? status(of: app).installedURL else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in }
    }

    func quit(_ app: SuiteApp) {
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() }
    }

    private func quitAndWait(_ app: SuiteApp) async {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
        running.forEach { $0.terminate() }
        for _ in 0..<50 where running.contains(where: { !$0.isTerminated }) {
            try? await Task.sleep(for: .milliseconds(200))
        }
        running.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
    }

    func revealInFinder(_ app: SuiteApp) {
        guard let url = status(of: app).installedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openReleasePage(_ app: SuiteApp) {
        let url = status(of: app).latest?.url ?? URL(string: "https://github.com/gaddlyfr/\(app.repository)")!
        NSWorkspace.shared.open(url)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            checkError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
