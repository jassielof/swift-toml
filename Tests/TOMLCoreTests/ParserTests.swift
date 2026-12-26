import TOMLCore
import Testing

@Suite("Parser")
struct ParserTests {
    @Test func scalars() throws {
        let table = try TOMLParser.parse(
            """
            s = "hello"
            i = 42
            neg = -17
            hex = 0xDEAD_BEEF
            oct = 0o755
            bin = 0b1101
            f = 3.14
            e = 6.02e23
            inf = -inf
            b = true
            """)
        #expect(table["s"] == "hello")
        #expect(table["i"] == 42)
        #expect(table["neg"] == -17)
        #expect(table["hex"] == 0xDEAD_BEEF)
        #expect(table["oct"] == 0o755)
        #expect(table["bin"] == 0b1101)
        #expect(table["f"] == 3.14)
        #expect(table["e"] == 6.02e23)
        #expect(table["inf"]?.floatValue == -.infinity)
        #expect(table["b"] == true)
    }

    @Test func integerLimits() throws {
        let table = try TOMLParser.parse("max = 9223372036854775807\nmin = -9223372036854775808")
        #expect(table["max"]?.integerValue == .max)
        #expect(table["min"]?.integerValue == .min)
        #expect(throws: TOMLParseError.self) { try TOMLParser.parse("x = 9223372036854775808") }
        #expect(throws: TOMLParseError.self) { try TOMLParser.parse("x = -9223372036854775809") }
        #expect(throws: TOMLParseError.self) { try TOMLParser.parse("x = 0xFFFFFFFFFFFFFFFF") }
    }

    @Test func invalidNumbers() {
        for bad in ["x = 01", "x = 1__0", "x = _1", "x = 1_", "x = 1.", "x = .5", "x = 1e", "x = +0x1", "x = 0x", "x = 1.e3"] {
            #expect(throws: TOMLParseError.self, "\(bad)") { try TOMLParser.parse(bad) }
        }
    }

    @Test func nanKeepsSign() throws {
        let table = try TOMLParser.parse("a = nan\nb = -nan\nc = +nan")
        #expect(table["a"]?.floatValue?.isNaN == true)
        #expect(table["b"]?.floatValue?.sign == .minus)
        #expect(table["c"]?.floatValue?.sign == .plus)
    }

    @Test func strings() throws {
        let table = try TOMLParser.parse(
            #"""
            basic = "tab\there \u00e9 \U0001F600 \"q\""
            literal = 'C:\path\n'
            multi = """
            first
            second \
               third"""
            raw = '''
            keep \n as-is'''
            """#)
        #expect(table["basic"] == "tab\there é 😀 \"q\"")
        #expect(table["literal"] == #"C:\path\n"#)
        #expect(table["multi"] == "first\nsecond third")
        #expect(table["raw"] == #"keep \n as-is"#)
    }

    @Test func crlfInMultilineStringsIsNormalized() throws {
        let table = try TOMLParser.parse("a = \"\"\"\r\nx\r\ny\"\"\"\r\nb = '''\r\nx\r\ny'''")
        #expect(table["a"] == "x\ny")
        #expect(table["b"] == "x\ny")
    }

    @Test func quotesAtEndOfMultilineString() throws {
        let table = try TOMLParser.parse("a = \"\"\"x\"\"\"\"\"\nb = '''y'''''")
        #expect(table["a"] == "x\"\"")
        #expect(table["b"] == "y''")
    }

    @Test func invalidEscapesAndScalars() {
        for bad in [#"x = "\q""#, #"x = "\uD800""#, #"x = "\U00110000""#, #"x = "\u12""#, "x = \"a\nb\"", "x = \"\u{7F}\""] {
            #expect(throws: TOMLParseError.self, "\(bad)") { try TOMLParser.parse(bad) }
        }
    }

    @Test func keys() throws {
        let table = try TOMLParser.parse(
            """
            bare-key_1 = 1
            "quoted key" = 2
            'literal key' = 3
            a . b . c = 4
            "" = 5
            """)
        #expect(table["bare-key_1"] == 1)
        #expect(table["quoted key"] == 2)
        #expect(table["literal key"] == 3)
        #expect(table[path: "a", "b", "c"] == 4)
        #expect(table[""] == 5)
    }

    @Test func tablesAndArraysOfTables() throws {
        let table = try TOMLParser.parse(
            """
            [server]
            host = "localhost"
            [server.tls]
            enabled = true
            [[products]]
            name = "a"
            [[products]]
            name = "b"
            [products.meta]
            tag = 1
            """)
        #expect(table[path: "server", "tls", "enabled"] == true)
        #expect(table["products"]?[0]?["name"] == "a")
        #expect(table["products"]?[1]?[path: "meta", "tag"] == 1)
    }

    @Test func dottedKeysAndImplicitTables() throws {
        let table = try TOMLParser.parse(
            """
            fruit.apple.color = "red"
            fruit.apple.taste.sweet = true
            [x.y.z]
            w = 1
            [x]
            v = 2
            """)
        #expect(table[path: "fruit", "apple", "color"] == "red")
        #expect(table[path: "fruit", "apple", "taste", "sweet"] == true)
        #expect(table[path: "x", "y", "z", "w"] == 1)
        #expect(table[path: "x", "v"] == 2)
    }

    @Test func redefinitionIsRejected() {
        let documents = [
            "a = 1\na = 2",
            "[a]\n[a]",
            "a = 1\n[a]",
            "[a]\nb = 1\n[a.b]",
            "[[a]]\n[a]",
            "[a]\n[[a]]",
            "a = [1]\n[[a]]",
            "a = {b = 1}\n[a.c]",
            "a = {b = 1}\na.c = 2",
            "[a.b.c]\nz = 1\n[a]\nb.c.t = 1",
            "fruit.apple = 1\n[fruit.apple]",
            "[fruit]\napple.color = 1\n[fruit.apple]",
        ]
        for document in documents {
            #expect(throws: TOMLParseError.self, "\(document)") { try TOMLParser.parse(document) }
        }
    }

    @Test func dateTimes() throws {
        let table = try TOMLParser.parse(
            """
            odt1 = 1979-05-27T07:32:00Z
            odt2 = 1979-05-27 00:32:00.999999-07:00
            ldt = 1979-05-27T07:32:00
            ld = 1979-05-27
            lt = 07:32:00.5
            """)
        #expect(
            table["odt1"]?.offsetDateTimeValue
                == TOMLOffsetDateTime(
                    date: .init(year: 1979, month: 5, day: 27), time: .init(hour: 7, minute: 32), offsetMinutes: 0))
        #expect(table["odt2"]?.offsetDateTimeValue?.offsetMinutes == -420)
        #expect(table["odt2"]?.offsetDateTimeValue?.time.nanosecond == 999_999_000)
        #expect(table["ldt"]?.localDateTimeValue?.time.hour == 7)
        #expect(table["ld"]?.localDateValue == .init(year: 1979, month: 5, day: 27))
        #expect(table["lt"]?.localTimeValue?.nanosecond == 500_000_000)
    }

    @Test func invalidDateTimes() {
        for bad in ["x = 1979-02-30", "x = 1979-13-01", "x = 24:00:00", "x = 1979-05-27T07:32:00+25:00", "x = 07:32:0", "x = 1979-05-27T", "x = 1979-5-27"] {
            #expect(throws: TOMLParseError.self, "\(bad)") { try TOMLParser.parse(bad) }
        }
        #expect(throws: TOMLParseError.self) { try TOMLParser.parse("x = 07:32", options: .init(version: .v1_0)) }
    }

    @Test func dateWithTrailingCommentIsNotADateTime() throws {
        let table = try TOMLParser.parse("d = 1979-05-27 # comment")
        #expect(table["d"]?.localDateValue != nil)
    }

    @Test func inlineTablesAndArrays() throws {
        let table = try TOMLParser.parse(
            """
            point = { x = 1, y = 2, nested = { z = 3 } }
            list = [1, 2, # comment
              3,
            ]
            empty = {}
            mixed = [1, "a", [true], { k = 1 }]
            """)
        #expect(table[path: "point", "nested", "z"] == 3)
        #expect(table["list"]?.arrayValue?.count == 3)
        #expect(table["empty"] == .table(TOMLTable()))
        #expect(table["mixed"]?.arrayValue?.count == 4)
    }

    @Test func version11InlineTableExtensions() throws {
        let source = "a = {\n  b = 1, # c\n  d = 2,\n}"
        let table = try TOMLParser.parse(source)
        #expect(table[path: "a", "d"] == 2)
        #expect(throws: TOMLParseError.self) { try TOMLParser.parse(source, options: .init(version: .v1_0)) }
    }

    @Test func version11Escapes() throws {
        #expect(try TOMLParser.parse(#"x = "\e\x41""#)["x"] == "\u{1B}A")
        #expect(throws: TOMLParseError.self) { try TOMLParser.parse(#"x = "\e""#, options: .init(version: .v1_0)) }
        #expect(throws: TOMLParseError.self) { try TOMLParser.parse(#"x = "\x41""#, options: .init(version: .v1_0)) }
    }

    @Test func bareKeysAreAsciiOnly() throws {
        for version in TOMLVersion.allCases {
            #expect(throws: TOMLParseError.self) { try TOMLParser.parse("ключ = 1", options: .init(version: version)) }
        }
        #expect(try TOMLParser.parse("\"ключ\" = 1")["ключ"] == 1)
    }

    @Test func nestingDepthIsBounded() {
        let deep = "x = " + String(repeating: "[", count: 1000) + String(repeating: "]", count: 1000)
        do {
            _ = try TOMLParser.parse(deep)
            Issue.record("expected failure")
        } catch {
            #expect(error.kind == .nestingTooDeep)
        }
        let ok = "x = " + String(repeating: "[", count: 100) + String(repeating: "]", count: 100)
        #expect(throws: Never.self) { try TOMLParser.parse(ok) }
    }

    @Test func diagnosticsCarryPosition() {
        do {
            _ = try TOMLParser.parse("name = \"ok\"\nbroken = [1,,2]\n")
            Issue.record("expected failure")
        } catch {
            #expect(error.line == 2)
            #expect(error.column == 13)
            #expect(!error.message.isEmpty)
        }
    }

    @Test func invalidUTF8IsRejected() {
        do {
            _ = try TOMLParser.parse(utf8: [0x61, 0x20, 0x3D, 0x20, 0x22, 0xFF, 0x22])
            Issue.record("expected failure")
        } catch {
            #expect(error.kind == .invalidUTF8)
        }
    }

    @Test func controlCharactersAndCarriageReturns() {
        for bad in ["# bad \u{01}", "a = 1 \r b = 2", "a = 'x\u{0}y'", "# comment\r"] {
            #expect(throws: TOMLParseError.self, "\(bad.debugDescription)") { try TOMLParser.parse(bad) }
        }
    }

    @Test func emptyAndCommentOnlyDocuments() throws {
        #expect(try TOMLParser.parse("").isEmpty)
        #expect(try TOMLParser.parse("# nothing\n\n  # still nothing").isEmpty)
        #expect(try TOMLParser.parse("a = 1\r\nb = 2\r\n").count == 2)
    }

    @Test func byteOrderMarkIsSkipped() throws {
        #expect(try TOMLParser.parse("\u{FEFF}a = 1")["a"] == 1)
    }

    @Test func insertionOrderIsPreserved() throws {
        let table = try TOMLParser.parse("z = 1\na = 2\nm = 3")
        #expect(table.keys == ["z", "a", "m"])
    }
}
