import TOMLCore
import Testing

@Suite("Serializer")
struct SerializerTests {
    @Test func producesReadableOutput() throws {
        var server = TOMLTable()
        server["host"] = "localhost"
        server["ports"] = [80, 443]
        var root = TOMLTable()
        root["title"] = "demo"
        root["server"] = .table(server)
        let text = try TOMLSerializer.serialize(root)
        #expect(
            text == """
                title = "demo"

                [server]
                host = "localhost"
                ports = [80, 443]

                """)
    }

    @Test func arraysOfTablesUseDoubleBrackets() throws {
        let table = try TOMLParser.parse("[[a]]\nx = 1\n[[a]]\nx = 2\n[a.sub]\ny = 3")
        let text = try TOMLSerializer.serialize(table)
        #expect(text.contains("[[a]]"))
        #expect(try TOMLParser.parse(text) == table)
    }

    @Test func inlineArrayOfTablesOption() throws {
        let table = try TOMLParser.parse("a = [{x = 1}, {x = 2}]")
        let text = try TOMLSerializer.serialize(table, options: .init(useArrayTableSyntax: false))
        #expect(text == "a = [{ x = 1 }, { x = 2 }]\n")
    }

    @Test func quotesKeysAndEscapesStrings() throws {
        var table = TOMLTable()
        table["needs quotes"] = "line1\nline2\t\"q\" \\ \u{1}\u{7F}"
        table[""] = "empty key"
        let text = try TOMLSerializer.serialize(table)
        #expect(try TOMLParser.parse(text) == table)
    }

    @Test func floatsRoundTrip() throws {
        let values: [Double] = [0, -0.0, 1, 1.5, 1e-7, 1e22, .pi, .infinity, -.infinity, .greatestFiniteMagnitude, .leastNonzeroMagnitude]
        for value in values {
            let text = try TOMLSerializer.serialize(["x": .float(value)])
            #expect(try TOMLParser.parse(text)["x"] == .float(value), "\(text)")
        }
        #expect(TOMLSerializer.formatFloat(.nan) == "nan")
        #expect(TOMLSerializer.formatFloat(3) == "3.0")
    }

    @Test func dateTimesRoundTrip() throws {
        let source = "a = 1979-05-27T07:32:00.123456789-07:00\nb = 1979-05-27T07:32:00\nc = 1979-05-27\nd = 07:32:00.5"
        let table = try TOMLParser.parse(source)
        #expect(try TOMLParser.parse(TOMLSerializer.serialize(table)) == table)
    }

    @Test func invalidDateTimeThrows() {
        let table: TOMLTable = ["d": .localDate(.init(year: 2024, month: 2, day: 31))]
        #expect(throws: TOMLSerializationError.self) { try TOMLSerializer.serialize(table) }
    }

    @Test func emptyTablesAreKept() throws {
        let table = try TOMLParser.parse("[a]\n[b.c]")
        #expect(try TOMLParser.parse(TOMLSerializer.serialize(table)) == table)
    }
}

@Suite("Value model")
struct ValueTests {
    @Test func tableSubscriptKeepsOrder() {
        var table = TOMLTable()
        table["b"] = 1
        table["a"] = 2
        table["b"] = 3
        #expect(table.keys == ["b", "a"])
        table["b"] = nil
        #expect(table.keys == ["a"])
        #expect(table.count == 1)
    }

    @Test func equalityIgnoresOrder() {
        let a: TOMLTable = ["x": 1, "y": 2]
        let b: TOMLTable = ["y": 2, "x": 1]
        #expect(a == b)
        #expect(Set([TOMLValue.table(a), .table(b)]).count == 1)
    }

    @Test func floatEquality() {
        #expect(TOMLValue.float(.nan) == .float(-.nan))
        #expect(TOMLValue.float(0) != .float(-0.0))
        #expect(TOMLValue.integer(1) != .float(1))
    }

    @Test func accessors() {
        let value: TOMLValue = ["a": ["b": [1, 2, 3]]]
        #expect(value[path: "a", "b"]?[1] == 2)
        #expect(value[path: "a", "missing"] == nil)
        #expect(value["a"]?.typeName == "table")
    }

    @Test func unixTimeConversion() {
        let date = TOMLOffsetDateTime(unixSeconds: 0)
        #expect(date.description == "1970-01-01T00:00:00Z")
        #expect(TOMLOffsetDateTime(unixSeconds: 1_000_000_000, offsetMinutes: 60).unixSeconds == 1_000_000_000)
        #expect(TOMLOffsetDateTime(unixSeconds: -1).description == "1969-12-31T23:59:59Z")
    }

    @Test func descriptions() {
        #expect(TOMLLocalTime(hour: 1, minute: 2, second: 3, nanosecond: 120_000_000).description == "01:02:03.12")
        #expect(TOMLLocalDate(year: 5, month: 1, day: 2).description == "0005-01-02")
        let offset = TOMLOffsetDateTime(date: .init(year: 2000, month: 1, day: 1), time: .init(hour: 0, minute: 0), offsetMinutes: -330)
        #expect(offset.description == "2000-01-01T00:00:00-05:30")
    }
}
