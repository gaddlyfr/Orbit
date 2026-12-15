import XCTest
import SwiftUI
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
        try writer.set(.custom(0x020304), for: "a")
        reader.reload()
        XCTAssertEqual(reader.accent(for: "a"), .custom(0x020304))
        XCTAssertEqual(reader.accent(for: "a").ink, Color.white)
        XCTAssertEqual(AppAccent.custom(0xFFFF00).ink, Color.black)
        XCTAssertEqual(AppAccent.rgb(AppAccent.custom(0x020304).base), 0x020304)
        XCTAssertNil(AppAccent(rawValue: "#+12345"))
        XCTAssertNil(AppAccent(rawValue: "#aabb"))
        try restarted.set(.blue, for: "b")
        reader.reload()
        XCTAssertEqual(reader.accent(for: "a"), .custom(0x020304))
        try writer.set(.violet, for: "a")
        XCTAssertEqual(writer.savedColor(for: "a"), .custom(0x020304))
        XCTAssertEqual(writer.accent(for: "b"), .blue)
        try Data("invalid".utf8).write(to: file)
        reader.reload()
        XCTAssertEqual(reader.accent(for: "b"), .violet)
    }
}
