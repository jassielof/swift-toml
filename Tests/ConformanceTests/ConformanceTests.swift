import Foundation
import TOMLCore
import TOMLTestSupport
import Testing

/// Locates the vendored copy of the official `toml-test` suite (`Tests/Fixtures`).
enum Fixtures {
    static let root: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ConformanceTests
        .deletingLastPathComponent()  // Tests
        .appendingPathComponent("Fixtures")

    /// Test names (e.g. `valid/array/empty.toml`) that apply to a TOML version.
    static func names(for version: TOMLVersion, prefix: String) -> [String] {
        let list = version == .v1_0 ? "files-toml-1.0.0" : "files-toml-1.1.0"
        guard let text = try? String(contentsOf: root.appendingPathComponent(list), encoding: .utf8) else {
            return []
        }
        return text.split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { $0.hasPrefix(prefix) && $0.hasSuffix(".toml") }
            .filter { FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path) }
    }

    static func bytes(_ name: String) throws -> [UInt8] {
        [UInt8](try Data(contentsOf: root.appendingPathComponent(name)))
    }
}

struct FixtureCase: Sendable, CustomTestStringConvertible {
    let name: String
    let version: TOMLVersion
    var testDescription: String { "\(version == .v1_0 ? "1.0" : "1.1") \(name)" }

    static func all(_ prefix: String) -> [FixtureCase] {
        TOMLVersion.allCases.flatMap { version in
            Fixtures.names(for: version, prefix: prefix).map { FixtureCase(name: $0, version: version) }
        }
    }
}

@Suite("toml-test conformance")
struct ConformanceTests {
    @Test("fixtures are present")
    func fixturesPresent() {
        #expect(Fixtures.names(for: .v1_1, prefix: "valid/").count > 100)
        #expect(Fixtures.names(for: .v1_1, prefix: "invalid/").count > 100)
    }

    @Test("valid documents decode to the expected values", arguments: FixtureCase.all("valid/"))
    func valid(_ fixture: FixtureCase) throws {
        let input = try Fixtures.bytes(fixture.name)
        let options = TOMLParseOptions(version: fixture.version)
        let actual = try TOMLParser.parse(utf8: input, options: options)

        let expectedName = String(fixture.name.dropLast(5)) + ".json"
        let expectedJSON = try JSON.parse(Fixtures.bytes(expectedName))
        let expected = try TaggedJSON.decodeTable(expectedJSON)
        #expect(actual == expected)
    }

    @Test("invalid documents are rejected", arguments: FixtureCase.all("invalid/"))
    func invalid(_ fixture: FixtureCase) throws {
        let input = try Fixtures.bytes(fixture.name)
        let options = TOMLParseOptions(version: fixture.version)
        #expect(throws: TOMLParseError.self) {
            _ = try TOMLParser.parse(utf8: input, options: options)
        }
    }

    @Test("valid documents survive a serialize/parse round trip", arguments: FixtureCase.all("valid/"))
    func roundTrip(_ fixture: FixtureCase) throws {
        let options = TOMLParseOptions(version: fixture.version)
        let table = try TOMLParser.parse(utf8: Fixtures.bytes(fixture.name), options: options)
        let text = try TOMLSerializer.serialize(table)
        let reparsed = try TOMLParser.parse(text, options: .init(version: .v1_0 == fixture.version ? .v1_0 : .v1_1))
        #expect(reparsed == table)
    }

    @Test("tagged JSON encoder input produces equivalent TOML", arguments: FixtureCase.all("valid/").filter { $0.version == .v1_1 })
    func encoder(_ fixture: FixtureCase) throws {
        let expectedName = String(fixture.name.dropLast(5)) + ".json"
        let table = try TaggedJSON.decodeTable(JSON.parse(Fixtures.bytes(expectedName)))
        let text = try TOMLSerializer.serialize(table)
        #expect(try TOMLParser.parse(text) == table)
    }
}
