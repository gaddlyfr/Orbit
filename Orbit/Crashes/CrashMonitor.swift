import AppKit
import Observation
import UserNotifications

/// Awarie zgrupowane po podpisie (ta sama wersja, wyjątek i miejsce w kodzie).
struct CrashGroup: Identifiable, Equatable, Sendable {
    var id: String { signature }
    let signature: String
    /// Od najnowszego.
    let reports: [CrashReport]
    let unseenCount: Int

    var latest: CrashReport { reports[0] }
    var count: Int { reports.count }
    var isUnseen: Bool { unseenCount > 0 }
}

/// Wykrywa padnięcia moich aplikacji: czyta raporty `.ips` z `~/Library/Logs/DiagnosticReports`
/// (także `Retired/`), pilnuje katalogu i powiadamia o nowych awariach.
@Observable
@MainActor
final class CrashMonitor {
    struct WatchedApp: Sendable, Hashable {
        let name: String
        let bundleID: String
        let repository: String
    }

    static let watchedApps: [WatchedApp] = SuiteApp.all.map { WatchedApp(name: $0.name, bundleID: $0.bundleID, repository: $0.repository) }
        + [WatchedApp(name: "Orbit", bundleID: "com.local.orbit", repository: "Orbit")]

    /// Ile dni wstecz pokazywać awarie.
    static let retentionDays = 30

    private(set) var reports: [CrashReport] = []
    private(set) var isScanning = false
    private(set) var copiedReportID: String?
    var notificationsEnabled: Bool {
        didSet { defaults.set(notificationsEnabled, forKey: Keys.notifications) }
    }
    /// Otwiera główne okno (ustawiane przez widok, który ma dostęp do `openWindow`).
    @ObservationIgnored var openMainWindow: (() -> Void)?

    private var seenIDs: Set<String>
    @ObservationIgnored private let watchSince: Date
    @ObservationIgnored private let directories: [URL]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var knownIDs: Set<String>?
    @ObservationIgnored private var sources: [DispatchSourceFileSystemObject] = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var pendingScan: Task<Void, Never>?
    @ObservationIgnored private var notificationDelegate: NotificationDelegate?

    private enum Keys {
        static let seen = "seenCrashIDs"
        static let since = "crashWatchSince"
        static let notifications = "crashNotifications"
    }

    nonisolated static var defaultDirectories: [URL] {
        let logs = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/DiagnosticReports")
        return [logs, logs.appending(path: "Retired")]
    }

    init(directories: [URL] = CrashMonitor.defaultDirectories, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.directories = directories
        self.defaults = defaults
        self.now = now
        seenIDs = Set(defaults.stringArray(forKey: Keys.seen) ?? [])
        if let since = defaults.object(forKey: Keys.since) as? Date {
            watchSince = since
        } else {
            // Pierwsze uruchomienie: starsze awarie są na liście, ale nie liczą się jako nowe.
            watchSince = now()
            defaults.set(watchSince, forKey: Keys.since)
        }
        notificationsEnabled = defaults.object(forKey: Keys.notifications) as? Bool ?? true
    }

    // MARK: Grupy i stan

    var groups: [CrashGroup] {
        Dictionary(grouping: reports, by: \.signature)
            .map { signature, reports in
                let sorted = reports.sorted { $0.date > $1.date }
                return CrashGroup(signature: signature, reports: sorted, unseenCount: sorted.filter(isUnseen).count)
            }
            .sorted { $0.latest.date > $1.latest.date }
    }

    func isUnseen(_ report: CrashReport) -> Bool { report.date > watchSince && !seenIDs.contains(report.id) }

    func unseenCount(bundleID: String) -> Int { reports.filter { $0.bundleID == bundleID && isUnseen($0) }.count }

    var unseenCount: Int { reports.filter(isUnseen).count }

    func markSeen(_ group: CrashGroup) { markSeen(group.reports) }

    func markAllSeen() { markSeen(reports) }

    private func markSeen(_ reports: [CrashReport]) {
        seenIDs.formUnion(reports.map(\.id))
        // Zapisujemy tylko identyfikatory raportów, które jeszcze istnieją.
        let current = Set(self.reports.map(\.id))
        defaults.set(Array(seenIDs.intersection(current)).sorted(), forKey: Keys.seen)
    }

    // MARK: Odczyt raportów

    func scan() async {
        isScanning = true
        defer { isScanning = false }
        let directories = directories
        let cutoff = now().addingTimeInterval(-Double(Self.retentionDays) * 86400)
        let watched = Self.watchedApps
        let found = await Task.detached(priority: .utility) {
            Self.readReports(in: directories, watched: watched, newerThan: cutoff)
        }.value
        let isFirstScan = knownIDs == nil
        let newReports = found.filter { !(knownIDs?.contains($0.id) ?? true) && isUnseen($0) }
        knownIDs = Set(found.map(\.id))
        reports = found
        if !isFirstScan, !newReports.isEmpty { notify(about: newReports) }
    }

    nonisolated static func readReports(in directories: [URL], watched: [WatchedApp], newerThan cutoff: Date) -> [CrashReport] {
        let names = watched.map { $0.name + "-" }
        let bundleIDs = Set(watched.map(\.bundleID))
        var seen = Set<String>()
        var result: [CrashReport] = []
        for directory in directories {
            let files = (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
            for file in files where file.pathExtension == "ips" && names.contains(where: file.lastPathComponent.hasPrefix) {
                let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                // Awarie w testach i buildach z Xcode pomijamy — liczą się tylko wydane wersje.
                guard modified >= cutoff, let report = CrashReport.load(from: file), !report.isDevelopmentBuild,
                      bundleIDs.contains(report.bundleID), report.date >= cutoff, seen.insert(report.id).inserted else { continue }
                result.append(report)
            }
        }
        return result.sorted { $0.date > $1.date }
    }

    // MARK: Pilnowanie katalogu

    /// Pilnuje katalogów raportów i sprawdza je po zakończeniu którejś z moich aplikacji.
    func start() {
        Task { await scan() }
        for directory in directories {
            let descriptor = open(directory.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename], queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.scheduleScan(after: .seconds(1)) }
            }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            sources.append(source)
        }
        let bundleIDs = Set(Self.watchedApps.map(\.bundleID))
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let id = app?.bundleIdentifier, bundleIDs.contains(id) else { return }
            // ReportCrash zapisuje raport kilka sekund po padnięciu.
            MainActor.assumeIsolated { self?.scheduleScan(after: .seconds(5)) }
        })
        setUpNotifications()
    }

    private func scheduleScan(after delay: Duration) {
        pendingScan?.cancel()
        pendingScan = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.scan()
        }
    }

    // MARK: Akcje

    func diagnostics(for report: CrashReport) async -> String {
        let symbols = await Symbolicator.symbolicate(report)
        return report.diagnostics(symbols: symbols)
    }

    /// Kopiuje diagnostykę do schowka (z nazwami funkcji, gdy jest dSYM) i oznacza awarię jako przejrzaną.
    func copyDiagnostics(_ group: CrashGroup) async {
        var text = await diagnostics(for: group.latest)
        if group.count > 1 {
            let dates = group.reports.prefix(10).map { $0.date.formatted(date: .abbreviated, time: .shortened) }
            text += "\n\n" + String(localized: "Ta sama awaria \(group.count)×, ostatnio: \(dates.joined(separator: ", "))")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        markSeen(group)
        copiedReportID = group.latest.id
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if self?.copiedReportID == group.latest.id { self?.copiedReportID = nil }
        }
    }

    func reportIssue(_ group: CrashGroup) async {
        let report = group.latest
        guard let repository = Self.watchedApps.first(where: { $0.bundleID == report.bundleID })?.repository else { return }
        let text = await diagnostics(for: report)
        if let url = report.issueURL(repository: repository, diagnostics: text) { NSWorkspace.shared.open(url) }
        markSeen(group)
    }

    func reveal(_ report: CrashReport) {
        NSWorkspace.shared.activateFileViewerSelecting([report.fileURL])
    }

    func openInConsole(_ report: CrashReport) {
        let console = URL(fileURLWithPath: "/System/Applications/Utilities/Console.app")
        NSWorkspace.shared.open([report.fileURL], withApplicationAt: console, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Powiadomienia

    nonisolated private static let categoryID = "crash"
    nonisolated private static let copyActionID = "copy"

    private func setUpNotifications() {
        let center = UNUserNotificationCenter.current()
        let copy = UNNotificationAction(identifier: Self.copyActionID, title: String(localized: "Kopiuj diagnostykę"))
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.categoryID, actions: [copy], intentIdentifiers: [])])
        let delegate = NotificationDelegate { [weak self] reportID, action in
            guard let self else { return }
            if action == Self.copyActionID, let group = groups.first(where: { $0.reports.contains { $0.id == reportID } }) {
                Task { await self.copyDiagnostics(group) }
            } else {
                NSApp.activate(ignoringOtherApps: true)
                openMainWindow?()
            }
        }
        center.delegate = delegate
        notificationDelegate = delegate
    }

    private func notify(about newReports: [CrashReport]) {
        guard notificationsEnabled else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let center = UNUserNotificationCenter.current()
            for report in Dictionary(grouping: newReports, by: \.bundleID).values.compactMap({ $0.max { $0.date < $1.date } }) {
                let content = UNMutableNotificationContent()
                content.title = String(localized: "\(report.appName): nieoczekiwane zamknięcie")
                content.body = String(localized: "Wersja \(report.appVersion) · \(report.messages.first ?? report.reason)")
                content.sound = .default
                content.categoryIdentifier = Self.categoryID
                content.userInfo = ["reportID": report.id]
                center.add(UNNotificationRequest(identifier: report.id, content: content, trigger: nil))
            }
        }
    }
}

/// Kliknięcie powiadomienia: „Kopiuj diagnostykę” albo otwarcie okna Orbit.
private final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    let handler: @MainActor (String, String) -> Void

    init(handler: @escaping @MainActor (String, String) -> Void) { self.handler = handler }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let reportID = response.notification.request.content.userInfo["reportID"] as? String ?? ""
        let action = response.actionIdentifier
        Task { @MainActor in
            handler(reportID, action)
            completionHandler()
        }
    }
}
