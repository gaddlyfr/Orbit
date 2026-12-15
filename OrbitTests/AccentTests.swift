import XCTest
import GaddlyUI
@testable import Orbit

final class AccentTests: XCTestCase {
    @MainActor
    func testIndependentAccentsAndReset() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "Appearance.json")
        let writer = AccentStore(file: file)
        let reader = AccentStore(file: file)
        XCTAssertEqual(reader.accent(for: "a"), .violet)
        try writer.set(.white, for: "a")
        try writer.set(.mint, for: "b")
        reader.reload()
        XCTAssertEqual(reader.accent(for: "a"), .white)
        XCTAssertEqual(reader.accent(for: "b"), .mint)
        try writer.set(.violet, for: "a")
        let restarted = AccentStore(file: file)
        XCTAssertEqual(restarted.accent(for: "a"), .violet)
        XCTAssertEqual(restarted.accent(for: "b"), .mint)
        try Data("invalid".utf8).write(to: file)
        reader.reload()
        XCTAssertEqual(reader.accent(for: "b"), .violet)
    }
}
