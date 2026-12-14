import Foundation

/// Raport awarii z `~/Library/Logs/DiagnosticReports/*.ips` (format JSON: pierwsza linia to nagłówek, reszta to treść).
struct CrashReport: Identifiable, Equatable, Sendable {
    struct Frame: Equatable, Sendable {
        let image: String
        let imageOffset: UInt64
        let symbol: String?
        let symbolOffset: Int?
        let sourceFile: String?
        let sourceLine: Int?
        /// Ramka z pliku wykonywalnego samej aplikacji (nie z bibliotek systemowych).
        let isOwnCode: Bool
    }

    let id: String
    let fileURL: URL
    let appName: String
    let bundleID: String
    let appVersion: String
    let build: String
    let date: Date
    let osVersion: String
    let model: String?
    let exceptionType: String?
    let signal: String?
    let termination: String?
    /// „Application Specific Information”, np. komunikat `Fatal error: …` ze Swifta.
    let messages: [String]
    let crashedThread: Int
    let crashedQueue: String?
    let frames: [Frame]
    /// Plik wykonywalny aplikacji: do symbolizacji przez dSYM (`atos`).
    let binaryUUID: String?
    let binaryArch: String?
    let binaryBase: UInt64?
    /// Build z Xcode albo uruchomienie testów (XCTest, `<App>.debug.dylib`) — nie wydana wersja.
    let isDevelopmentBuild: Bool

    /// Krótki opis przyczyny: „EXC_BREAKPOINT (SIGTRAP)”.
    var reason: String {
        let type = exceptionType ?? String(localized: "Nieznany wyjątek")
        guard let signal, !type.contains(signal) else { return type }
        return "\(type) (\(signal))"
    }

    /// Te same awarie (wersja, wyjątek, pierwsze ramki własnego kodu) mają ten sam podpis — do grupowania.
    var signature: String {
        let own = frames.filter(\.isOwnCode).prefix(3).map { $0.symbol ?? String($0.imageOffset, radix: 16) }
        let top = own.isEmpty ? frames.prefix(3).map { $0.symbol ?? "\($0.image)+\($0.imageOffset)" } : Array(own)
        return ([bundleID, appVersion, exceptionType ?? "", messages.first ?? ""] + top).joined(separator: "|")
    }

    /// Najwyżej położona ramka własnego kodu: „Ferry + 0x10e734” albo nazwa funkcji, gdy raport ją ma.
    var topOwnFrame: String? {
        frames.first(where: \.isOwnCode).map { $0.symbol ?? "\($0.image) + 0x\(String($0.imageOffset, radix: 16))" }
    }
}

// MARK: - Odczyt

extension CrashReport {
    /// `bug_type` raportu awarii aplikacji (inne typy to np. zawieszenia i zużycie zasobów).
    static let crashBugType = "309"

    static func load(from url: URL) -> CrashReport? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return parse(data, fileURL: url)
    }

    static func parse(_ data: Data, fileURL: URL) -> CrashReport? {
        guard let newline = data.firstIndex(of: UInt8(ascii: "\n")),
              let header = try? JSONSerialization.jsonObject(with: data[..<newline]) as? [String: Any],
              header["bug_type"] as? String == crashBugType,
              let body = try? JSONSerialization.jsonObject(with: data[data.index(after: newline)...]) as? [String: Any]
        else { return nil }

        let bundleInfo = body["bundleInfo"] as? [String: Any] ?? [:]
        guard let bundleID = header["bundleID"] as? String ?? bundleInfo["CFBundleIdentifier"] as? String else { return nil }
        let appName = header["app_name"] as? String ?? header["name"] as? String ?? body["procName"] as? String ?? bundleID

        let images = body["usedImages"] as? [[String: Any]] ?? []
        let threads = body["threads"] as? [[String: Any]] ?? []
        let crashedIndex = body["faultingThread"] as? Int ?? threads.firstIndex { $0["triggered"] as? Bool == true } ?? 0
        let crashed = threads.indices.contains(crashedIndex) ? threads[crashedIndex] : [:]
        let ownImageIndex = images.firstIndex { ($0["CFBundleIdentifier"] as? String) == bundleID && ($0["name"] as? String) != nil }
            ?? images.firstIndex { ($0["name"] as? String) == appName }

        let frames: [Frame] = (crashed["frames"] as? [[String: Any]] ?? []).map { frame in
            let imageIndex = frame["imageIndex"] as? Int
            let image = imageIndex.flatMap { images.indices.contains($0) ? images[$0]["name"] as? String : nil } ?? "???"
            return Frame(image: image,
                         imageOffset: (frame["imageOffset"] as? NSNumber)?.uint64Value ?? 0,
                         symbol: frame["symbol"] as? String,
                         symbolOffset: frame["symbolLocation"] as? Int,
                         sourceFile: frame["sourceFile"] as? String,
                         sourceLine: frame["sourceLine"] as? Int,
                         isOwnCode: imageIndex != nil && imageIndex == ownImageIndex)
        }

        let exception = body["exception"] as? [String: Any] ?? [:]
        let termination = body["termination"] as? [String: Any] ?? [:]
        let terminationText = (termination["indicator"] as? String) ?? (termination["reasons"] as? [String])?.joined(separator: "; ")
        let os = body["osVersion"] as? [String: Any]
        let osText = os.map { "\($0["train"] as? String ?? "macOS") (\($0["build"] as? String ?? "?"))" }
            ?? header["os_version"] as? String ?? "macOS"
        let ownImage = ownImageIndex.map { images[$0] }

        let date = (header["timestamp"] as? String).flatMap(parseDate)
            ?? (body["captureTime"] as? String).flatMap(parseDate)
            ?? (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            ?? Date.distantPast

        return CrashReport(
            id: header["incident_id"] as? String ?? body["incident"] as? String ?? fileURL.lastPathComponent,
            fileURL: fileURL,
            appName: appName,
            bundleID: bundleID,
            appVersion: header["app_version"] as? String ?? bundleInfo["CFBundleShortVersionString"] as? String ?? "?",
            build: header["build_version"] as? String ?? bundleInfo["CFBundleVersion"] as? String ?? "?",
            date: date,
            osVersion: osText,
            model: body["modelCode"] as? String,
            exceptionType: exception["type"] as? String,
            signal: exception["signal"] as? String,
            termination: terminationText,
            messages: applicationSpecificInformation(body),
            crashedThread: crashedIndex,
            crashedQueue: crashed["queue"] as? String ?? crashed["name"] as? String,
            frames: Array(frames.prefix(60)),
            binaryUUID: (ownImage?["uuid"] as? String)?.uppercased(),
            binaryArch: ownImage?["arch"] as? String,
            binaryBase: (ownImage?["base"] as? NSNumber)?.uint64Value,
            isDevelopmentBuild: images.contains { image in
                let name = image["name"] as? String ?? ""
                return name == "XCTest" || name == "libXCTestBundleInject.dylib" || name.hasSuffix(".debug.dylib")
            }
        )
    }

    /// „2026-12-12 15:17:44.00 +0100” (nagłówek) albo „2026-12-12 15:17:41.0287 +0100” (`captureTime`).
    static func parseDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd HH:mm:ss.SS Z", "yyyy-MM-dd HH:mm:ss.SSSS Z", "yyyy-MM-dd HH:mm:ss Z"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    private static func applicationSpecificInformation(_ body: [String: Any]) -> [String] {
        var messages: [String] = []
        if let asi = body["asi"] as? [String: Any] {
            for key in asi.keys.sorted() {
                if let lines = asi[key] as? [String] { messages += lines } else if let line = asi[key] as? String { messages.append(line) }
            }
        }
        if let reason = (body["crashInfo"] as? [String: Any])?["reason"] as? String { messages.append(reason) }
        return messages.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

// MARK: - Diagnostyka do skopiowania

extension CrashReport {
    /// Zwięzły opis awarii w Markdownie — do wklejenia Claude albo do zgłoszenia na GitHubie.
    /// Ścieżki w katalogu domowym są skracane do `~` (bez nazwy użytkownika).
    /// - Parameter symbols: nazwy funkcji z dSYM dla ramek własnego kodu (klucz: przesunięcie w pliku).
    func diagnostics(symbols: [UInt64: String] = [:], frameLimit: Int = 25, homeDirectory: String = NSHomeDirectory()) -> String {
        var lines = ["### Awaria \(appName) \(appVersion) (\(build))", ""]
        lines.append("- Kiedy: \(Self.diagnosticsDateFormatter.string(from: date))")
        lines.append("- System: \(osVersion)" + (model.map { ", \($0)" } ?? ""))
        lines.append("- Wyjątek: \(reason)" + (termination.map { " — \($0)" } ?? ""))
        for message in messages { lines.append("- Komunikat: \(message)") }
        lines.append("- Wątek: \(crashedThread)" + (crashedQueue.map { " (\($0))" } ?? ""))
        if let binaryUUID {
            lines.append("- Plik: \(appName) \(binaryArch ?? "") UUID \(binaryUUID)" + (binaryBase.map { ", adres 0x\(String($0, radix: 16))" } ?? ""))
        }
        lines += ["", "```"]
        let width = frames.prefix(frameLimit).map(\.image.count).max() ?? 0
        for (index, frame) in frames.prefix(frameLimit).enumerated() {
            let image = frame.image.padding(toLength: max(width, 1), withPad: " ", startingAt: 0)
            let number = String(index).padding(toLength: 3, withPad: " ", startingAt: 0)
            var text: String
            if let symbol = symbols[frame.imageOffset], frame.isOwnCode {
                text = symbol
            } else if let symbol = frame.symbol {
                text = symbol + (frame.symbolOffset.map { " + \($0)" } ?? "")
            } else {
                text = "\(frame.image) + 0x\(String(frame.imageOffset, radix: 16))"
            }
            if let file = frame.sourceFile, let line = frame.sourceLine { text += " (\((file as NSString).lastPathComponent):\(line))" }
            lines.append("\(number)\(image)  \(text)")
        }
        if frames.count > frameLimit { lines.append("… (\(frames.count - frameLimit) więcej)") }
        lines += ["```", "", "Raport: `\(fileURL.path)`"]
        return Self.redactingHome(lines.joined(separator: "\n"), homeDirectory: homeDirectory)
    }

    static func redactingHome(_ text: String, homeDirectory: String) -> String {
        guard homeDirectory.count > 1 else { return text }
        return text.replacingOccurrences(of: homeDirectory, with: "~")
    }

    private static let diagnosticsDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter
    }()

    /// Strona „Nowe zgłoszenie” w repozytorium aplikacji z wypełnionym tytułem i treścią.
    func issueURL(repository: String, diagnostics: String) -> URL? {
        var components = URLComponents(string: "https://github.com/gaddlyfr/\(repository)/issues/new")
        let title = "Awaria \(appVersion): \(messages.first.map { String($0.prefix(80)) } ?? reason)"
        // GitHub obcina zbyt długie adresy — treść skracamy do bezpiecznej długości.
        components?.queryItems = [URLQueryItem(name: "title", value: title),
                                  URLQueryItem(name: "body", value: String(diagnostics.prefix(5000)))]
        return components?.url
    }
}
