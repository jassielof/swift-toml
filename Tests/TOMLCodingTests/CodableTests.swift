import Foundation
import TOMLCore
import TOMLCoding
import Testing

private struct Server: Codable, Equatable {
    var host: String
    var port: Int
    var tags: [String]
}

private struct Config: Codable, Equatable {
    var title: String
    var debug: Bool
    var ratio: Double
    var small: Float
    var retries: UInt8
    var timeout: Int? = nil
    var server: Server
    var replicas: [Server]
    var labels: [String: String]
    var released: TOMLLocalDate
    var updated: TOMLOffsetDateTime
}

private let sample = Config(
    title: "demo", debug: true, ratio: 0.25, small: 0.1, retries: 3, timeout: nil,
    server: Server(host: "a", port: 1, tags: ["x", "y"]),
    replicas: [Server(host: "b", port: 2, tags: []), Server(host: "c", port: 3, tags: ["z"])],
    labels: ["env": "prod", "tier": "1"],
    released: .init(year: 2024, month: 1, day: 31),
    updated: TOMLOffsetDateTime(unixSeconds: 1_700_000_000))

@Suite("Codable")
struct CodableTests {
    @Test func roundTrip() throws {
        let text = try TOMLEncoder().encode(sample)
        let decoded = try TOMLDecoder().decode(Config.self, from: text)
        #expect(decoded == sample)
    }

    @Test func encodedShape() throws {
        let table = try TOMLEncoder().encodeToTable(sample)
        #expect(table["title"] == "demo")
        #expect(table["timeout"] == nil)  // nil optionals are omitted
        #expect(table["small"] == 0.1)  // shortest representation
        #expect(table[path: "server", "port"] == 1)
        #expect(table["replicas"]?.arrayValue?.count == 2)
        #expect(table["released"]?.localDateValue != nil)
        #expect(table["updated"]?.offsetDateTimeValue != nil)
    }

    @Test func decodesFromText() throws {
        let config = try TOMLDecoder().decode(
            Server.self,
            from: """
                host = "localhost"
                port = 8080
                tags = ["a", "b"]
                """)
        #expect(config == Server(host: "localhost", port: 8080, tags: ["a", "b"]))
    }

    @Test func missingKeyReportsKeyNotFound() {
        do {
            _ = try TOMLDecoder().decode(Server.self, from: "host = 'x'\nport = 1")
            Issue.record("expected failure")
        } catch DecodingError.keyNotFound(let key, _) {
            #expect(key.stringValue == "tags")
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    @Test func typeMismatchHasCodingPath() {
        do {
            _ = try TOMLDecoder().decode(Server.self, from: "host = 'x'\nport = 'one'\ntags = []")
            Issue.record("expected failure")
        } catch DecodingError.typeMismatch(_, let context) {
            #expect(context.codingPath.map(\.stringValue) == ["port"])
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }

    @Test func integerRangeIsChecked() {
        struct Small: Decodable { var v: UInt8 }
        #expect(throws: DecodingError.self) { try TOMLDecoder().decode(Small.self, from: "v = 300") }
        #expect(throws: DecodingError.self) { try TOMLDecoder().decode(Small.self, from: "v = -1") }
    }

    @Test func integersConvertToFloats() throws {
        struct Number: Decodable { var v: Double }
        #expect(try TOMLDecoder().decode(Number.self, from: "v = 3").v == 3)
    }

    @Test func parseErrorsPropagate() {
        #expect(throws: TOMLParseError.self) { try TOMLDecoder().decode(Server.self, from: "host = ") }
    }

    @Test func largeUnsignedIntegersAreRejectedOnEncode() {
        struct Big: Encodable { var v: UInt64 }
        #expect(throws: EncodingError.self) { try TOMLEncoder().encode(Big(v: .max)) }
    }

    @Test func topLevelMustBeTable() {
        #expect(throws: EncodingError.self) { try TOMLEncoder().encode([1, 2, 3]) }
        #expect(throws: EncodingError.self) { try TOMLEncoder().encode("hi") }
    }

    @Test func nilInArraysIsRejected() {
        struct Holder: Encodable { var v: [Int?] }
        #expect(throws: EncodingError.self) { try TOMLEncoder().encode(Holder(v: [1, nil])) }
    }

    @Test func dictionariesAndNestedOptionals() throws {
        struct Holder: Codable, Equatable {
            var map: [String: [Int]]
            var maybe: String?
        }
        let value = Holder(map: ["a": [1], "b": []], maybe: "yes")
        let text = try TOMLEncoder().encode(value)
        #expect(try TOMLDecoder().decode(Holder.self, from: text) == value)
        let none = try TOMLDecoder().decode(Holder.self, from: "[map]")
        #expect(none == Holder(map: [:], maybe: nil))
    }

    @Test func enumsAndNestedUnkeyedContainers() throws {
        enum Level: String, Codable { case low, high }
        struct Holder: Codable, Equatable {
            var level: Level
            var grid: [[Int]]
            var pairs: [[String: Int]]
        }
        let value = Holder(level: .high, grid: [[1, 2], [3]], pairs: [["a": 1], ["b": 2]])
        let text = try TOMLEncoder().encode(value)
        #expect(try TOMLDecoder().decode(Holder.self, from: text) == value)
    }

    @Test func foundationDate() throws {
        struct Holder: Codable, Equatable { var at: Date }
        let value = Holder(at: Date(timeIntervalSince1970: 1_700_000_000.5))
        let text = try TOMLEncoder().encode(value)
        #expect(text.contains("2023-11-14T22:13:20.5Z"))
        #expect(try TOMLDecoder().decode(Holder.self, from: text) == value)
    }

    @Test func dynamicValuesPassThrough() throws {
        struct Holder: Codable, Equatable {
            var anything: TOMLValue
            var table: TOMLTable
        }
        let value = Holder(anything: [1, "two", [3]], table: ["k": true])
        let text = try TOMLEncoder().encode(value)
        #expect(try TOMLDecoder().decode(Holder.self, from: text) == value)
    }

    @Test func dateTypesWorkWithOtherCoders() throws {
        let data = try JSONEncoder().encode(["d": TOMLLocalDate(year: 2020, month: 2, day: 29)])
        #expect(String(decoding: data, as: UTF8.self) == #"{"d":"2020-02-29"}"#)
        let back = try JSONDecoder().decode([String: TOMLLocalDate].self, from: data)
        #expect(back["d"]?.day == 29)
    }

    @Test func decodesFromBytesAndTables() throws {
        let bytes = Array("host = 'h'\nport = 2\ntags = []".utf8)
        let fromBytes = try TOMLDecoder().decode(Server.self, from: bytes)
        let table = try TOMLParser.parse("host = 'h'\nport = 2\ntags = []")
        #expect(try TOMLDecoder().decode(Server.self, from: table) == fromBytes)
    }
}
