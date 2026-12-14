import Foundation

/// Zamienia przesunięcia w pliku aplikacji („Ferry + 0x10e734”) na nazwy funkcji i wiersze kodu.
/// Wydania nie mają symboli, więc potrzebny jest plik dSYM z tego samego builda (ten sam UUID).
/// Skill `wydanie` odkłada dSYM każdego wydania do `~/Library/Application Support/Orbit/dSYMs/`;
/// Orbit szuka tam, a potem przez Spotlight (np. archiwa Xcode). Bez dSYM albo bez `atos` (Xcode) — nic nie robi.
enum Symbolicator {
    static var dSYMDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/Orbit/dSYMs")
    }

    /// Nazwy funkcji dla ramek własnego kodu: [przesunięcie: „funkcja (Plik.swift:12)”].
    static func symbolicate(_ report: CrashReport, directories: [URL] = [dSYMDirectory]) async -> [UInt64: String] {
        guard let uuid = report.binaryUUID, let base = report.binaryBase else { return [:] }
        let offsets = Array(Set(report.frames.filter(\.isOwnCode).filter { $0.symbol == nil }.map(\.imageOffset))).sorted()
        guard !offsets.isEmpty else { return [:] }
        return await Task.detached(priority: .userInitiated) {
            guard let dwarf = findDWARF(uuid: uuid, binaryName: report.appName, directories: directories) else { return [:] }
            var arguments = ["atos", "-o", dwarf.path, "-l", "0x" + String(base, radix: 16)]
            if let arch = report.binaryArch { arguments += ["-arch", arch] }
            arguments += offsets.map { "0x" + String(base + $0, radix: 16) }
            guard let output = run("/usr/bin/xcrun", arguments) else { return [:] }
            let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            var result: [UInt64: String] = [:]
            for (offset, line) in zip(offsets, lines) {
                let cleaned = cleanAtosLine(line, binaryName: report.appName)
                if !cleaned.isEmpty, !cleaned.hasPrefix("0x") { result[offset] = cleaned }
            }
            return result
        }.value
    }

    /// „closure #1 in Foo.bar() (in Ferry) (Foo.swift:12)” → „closure #1 in Foo.bar() (Foo.swift:12)”.
    static func cleanAtosLine(_ line: String, binaryName: String) -> String {
        line.replacingOccurrences(of: " (in \(binaryName))", with: "").trimmingCharacters(in: .whitespaces)
    }

    /// Plik DWARF z dSYM o podanym UUID: najpierw w katalogach Orbit, potem przez Spotlight.
    static func findDWARF(uuid: String, binaryName: String, directories: [URL]) -> URL? {
        var candidates: [URL] = []
        for directory in directories {
            let items = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            candidates += items.filter { $0.pathExtension == "dSYM" }
        }
        if let found = run("/usr/bin/mdfind", ["com_apple_xcode_dsym_uuids == \(uuid)"]) {
            candidates += found.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
        }
        for dsym in candidates {
            let dwarfFolder = dsym.appending(path: "Contents/Resources/DWARF")
            let files = (try? FileManager.default.contentsOfDirectory(at: dwarfFolder, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.lastPathComponent == binaryName || files.count == 1 {
                if let uuids = run("/usr/bin/xcrun", ["dwarfdump", "--uuid", file.path]), uuids.uppercased().contains(uuid.uppercased()) {
                    return file
                }
            }
        }
        return nil
    }

    private static func run(_ executable: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
