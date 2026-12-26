/// The version of the TOML specification to accept.
public enum TOMLVersion: Sendable, Hashable, CaseIterable {
    /// TOML 1.0.0.
    case v1_0
    /// TOML 1.1.0: adds the `\e` and `\xHH` escapes, optional seconds in times,
    /// newlines, comments and trailing commas in inline tables.
    case v1_1
}

/// Options controlling ``TOMLParser``.
public struct TOMLParseOptions: Sendable, Hashable {
    /// The TOML version to accept. Defaults to ``TOMLVersion/v1_1``.
    public var version: TOMLVersion
    /// The maximum nesting depth of arrays and inline tables. Exceeding it
    /// produces ``TOMLErrorKind/nestingTooDeep`` instead of exhausting the stack.
    public var maximumNestingDepth: Int

    public init(version: TOMLVersion = .v1_1, maximumNestingDepth: Int = 128) {
        self.version = version
        self.maximumNestingDepth = maximumNestingDepth
    }
}

/// A fast, strict TOML parser producing ``TOMLTable`` values.
public enum TOMLParser {
    /// Parses a TOML document.
    ///
    /// - Throws: ``TOMLParseError`` describing the first problem found.
    public static func parse(
        _ text: String,
        options: TOMLParseOptions = .init()
    ) throws(TOMLParseError) -> TOMLTable {
        var text = text
        let result: Result<TOMLTable, TOMLParseError> = text.withUTF8 { buffer in
            run(buffer, options)
        }
        return try result.get()
    }

    /// Parses a TOML document given as UTF-8 bytes.
    ///
    /// The bytes are validated; invalid UTF-8 yields ``TOMLErrorKind/invalidUTF8``.
    public static func parse(
        utf8 bytes: [UInt8],
        options: TOMLParseOptions = .init()
    ) throws(TOMLParseError) -> TOMLTable {
        let result: Result<TOMLTable, TOMLParseError> = bytes.withUnsafeBufferPointer { buffer in
            guard validateUTF8(buffer) else {
                return .failure(
                    TOMLParseError(
                        kind: .invalidUTF8, message: "input is not valid UTF-8", offset: 0,
                        line: 1, column: 1))
            }
            return run(buffer, options)
        }
        return try result.get()
    }

    private static func run(
        _ buffer: UnsafeBufferPointer<UInt8>, _ options: TOMLParseOptions
    ) -> Result<TOMLTable, TOMLParseError> {
        var parser = DocumentParser(buffer: buffer, options: options)
        do {
            return .success(try parser.parseDocument())
        } catch {
            return .failure(error)
        }
    }

    /// Strict UTF-8 validation (rejects overlongs, surrogates and values above U+10FFFF).
    static func validateUTF8(_ buffer: UnsafeBufferPointer<UInt8>) -> Bool {
        var i = 0
        let n = buffer.count
        while i < n {
            let b0 = buffer[i]
            if b0 < 0x80 {
                i += 1
                continue
            }
            @inline(__always) func cont(_ k: Int) -> Bool {
                i + k < n && buffer[i + k] & 0xC0 == 0x80
            }
            switch b0 {
            case 0xC2...0xDF:
                guard cont(1) else { return false }
                i += 2
            case 0xE0:
                guard cont(1), buffer[i + 1] >= 0xA0, cont(2) else { return false }
                i += 3
            case 0xE1...0xEC, 0xEE...0xEF:
                guard cont(1), cont(2) else { return false }
                i += 3
            case 0xED:
                guard cont(1), buffer[i + 1] <= 0x9F, cont(2) else { return false }
                i += 3
            case 0xF0:
                guard cont(1), buffer[i + 1] >= 0x90, cont(2), cont(3) else { return false }
                i += 4
            case 0xF1...0xF3:
                guard cont(1), cont(2), cont(3) else { return false }
                i += 4
            case 0xF4:
                guard cont(1), buffer[i + 1] <= 0x8F, cont(2), cont(3) else { return false }
                i += 4
            default:
                return false
            }
        }
        return true
    }
}

// MARK: - Intermediate tree

/// How a table node has been brought into existence. Drives the "may this
/// table still be (re)defined" rules of the specification.
private final class TableNode {
    var keys: [String] = []
    var children: [String: Node] = [:]
    /// Defined by a `[header]` (or is the root).
    var explicit = false
    /// Created by a dotted key (`a.b = 1` creates `a`).
    var dotted = false

    func add(_ key: String, _ node: Node) {
        keys.append(key)
        children[key] = node
    }

    func toTable() -> TOMLTable {
        var table = TOMLTable(minimumCapacity: keys.count)
        for key in keys {
            table.appendUnchecked(key: key, value: children[key]!.toValue())
        }
        return table
    }
}

private final class ArrayNode {
    var items: [TableNode] = []
}

private enum Node {
    case value(TOMLValue)
    case table(TableNode)
    case tables(ArrayNode)

    func toValue() -> TOMLValue {
        switch self {
        case .value(let v): v
        case .table(let t): .table(t.toTable())
        case .tables(let a): .array(a.items.map { .table($0.toTable()) })
        }
    }
}

private struct KeyPath {
    var first: String
    var rest: [String] = []
    var start: Int

    var last: String { rest.last ?? first }
    var count: Int { rest.count + 1 }
    func component(_ i: Int) -> String { i == 0 ? first : rest[i - 1] }
}

// MARK: - Parser

private struct DocumentParser: ~Copyable {
    let buf: UnsafeBufferPointer<UInt8>
    let v11: Bool
    let maxDepth: Int
    var pos = 0
    var depth = 0

    init(buffer: UnsafeBufferPointer<UInt8>, options: TOMLParseOptions) {
        buf = buffer
        v11 = options.version == .v1_1
        maxDepth = options.maximumNestingDepth
        // Skip a UTF-8 byte order mark.
        if buf.count >= 3, buf[0] == 0xEF, buf[1] == 0xBB, buf[2] == 0xBF { pos = 3 }
    }

    // MARK: Primitives

    @inline(__always) var atEnd: Bool { pos >= buf.count }
    @inline(__always) func peek() -> UInt8 { pos < buf.count ? buf[pos] : 0 }
    @inline(__always) func peek(_ n: Int) -> UInt8 { pos + n < buf.count ? buf[pos + n] : 0 }

    func fail(_ kind: TOMLErrorKind, _ message: String, at offset: Int? = nil) -> TOMLParseError {
        let offset = min(offset ?? pos, buf.count)
        var line = 1
        var lineStart = 0
        var i = 0
        while i < offset {
            if buf[i] == 0x0A {
                line += 1
                lineStart = i + 1
            }
            i += 1
        }
        var column = 1
        i = lineStart
        while i < offset {
            if buf[i] & 0xC0 != 0x80 { column += 1 }
            i += 1
        }
        return TOMLParseError(kind: kind, message: message, offset: offset, line: line, column: column)
    }

    @inline(__always) mutating func skipBlanks() {
        while pos < buf.count, buf[pos] == 0x20 || buf[pos] == 0x09 { pos += 1 }
    }

    /// Consumes `\n` or `\r\n`. Returns false (consuming nothing) otherwise.
    @inline(__always) mutating func consumeNewline() -> Bool {
        if pos < buf.count {
            if buf[pos] == 0x0A {
                pos += 1
                return true
            }
            if buf[pos] == 0x0D, pos + 1 < buf.count, buf[pos + 1] == 0x0A {
                pos += 2
                return true
            }
        }
        return false
    }

    /// Skips a comment starting at `#`, validating its characters.
    mutating func skipComment() throws(TOMLParseError) {
        pos += 1
        while pos < buf.count {
            let b = buf[pos]
            if b == 0x0A { return }
            if b == 0x0D {
                if peek(1) == 0x0A { return }
                throw fail(.unexpectedToken, "bare carriage return is not allowed in a comment")
            }
            if (b < 0x20 && b != 0x09) || b == 0x7F {
                throw fail(.unexpectedToken, "control character is not allowed in a comment")
            }
            pos += 1
        }
    }

    /// Skips whitespace, newlines and comments.
    mutating func skipTrivia() throws(TOMLParseError) {
        while pos < buf.count {
            switch buf[pos] {
            case 0x20, 0x09: pos += 1
            case 0x0A: pos += 1
            case 0x0D:
                guard consumeNewline() else {
                    throw fail(.unexpectedToken, "bare carriage return is not allowed")
                }
            case 0x23: try skipComment()
            default: return
            }
        }
    }

    // MARK: Document

    mutating func parseDocument() throws(TOMLParseError) -> TOMLTable {
        let root = TableNode()
        root.explicit = true
        var current = root

        while true {
            try skipTrivia()
            if atEnd { break }

            if buf[pos] == UInt8(ascii: "[") {
                current = try parseHeader(root: root)
            } else {
                try parseKeyValue(into: current)
            }

            skipBlanks()
            if atEnd { break }
            if buf[pos] == UInt8(ascii: "#") { try skipComment() }
            if atEnd { break }
            guard consumeNewline() else {
                throw fail(.unexpectedToken, "expected a newline after the value")
            }
        }
        return root.toTable()
    }

    // MARK: Headers

    mutating func parseHeader(root: TableNode) throws(TOMLParseError) -> TableNode {
        let headerStart = pos
        pos += 1  // [
        let isArray = peek() == UInt8(ascii: "[")
        if isArray { pos += 1 }
        skipBlanks()
        let path = try parseKeyPath()
        skipBlanks()
        guard peek() == UInt8(ascii: "]"), !atEnd else {
            throw fail(atEnd ? .unexpectedEndOfInput : .unexpectedToken, "expected ']'")
        }
        pos += 1
        if isArray {
            guard peek() == UInt8(ascii: "]"), !atEnd else {
                throw fail(atEnd ? .unexpectedEndOfInput : .unexpectedToken, "expected ']]'")
            }
            pos += 1
        }

        var table = root
        let lastIndex = path.count - 1
        for i in 0...lastIndex {
            let key = path.component(i)
            let isLast = i == lastIndex
            switch table.children[key] {
            case nil:
                if isLast && isArray {
                    let array = ArrayNode()
                    let item = TableNode()
                    item.explicit = true
                    array.items.append(item)
                    table.add(key, .tables(array))
                    return item
                }
                let node = TableNode()
                node.explicit = isLast
                table.add(key, .table(node))
                table = node
            case .table(let node)?:
                if isLast {
                    guard !isArray else {
                        throw fail(
                            .duplicateDefinition,
                            "cannot define array of tables '\(key)': a table with that name exists",
                            at: headerStart)
                    }
                    guard !node.explicit, !node.dotted else {
                        throw fail(
                            .duplicateDefinition, "table '\(key)' is already defined",
                            at: headerStart)
                    }
                    node.explicit = true
                }
                table = node
            case .tables(let array)?:
                if isLast {
                    guard isArray else {
                        throw fail(
                            .duplicateDefinition,
                            "cannot define table '\(key)': an array of tables with that name exists",
                            at: headerStart)
                    }
                    let item = TableNode()
                    item.explicit = true
                    array.items.append(item)
                    return item
                }
                table = array.items[array.items.count - 1]
            case .value?:
                throw fail(
                    .duplicateDefinition, "key '\(key)' is already defined as a value",
                    at: headerStart)
            }
        }
        return table
    }

    // MARK: Key/value

    mutating func parseKeyValue(into table: TableNode) throws(TOMLParseError) {
        let path = try parseKeyPath()
        skipBlanks()
        guard !atEnd, buf[pos] == UInt8(ascii: "=") else {
            throw fail(atEnd ? .unexpectedEndOfInput : .unexpectedToken, "expected '=' after key")
        }
        pos += 1
        skipBlanks()
        let value = try parseValue()
        try assign(value, to: path, in: table)
    }

    private func assign(
        _ value: TOMLValue, to path: KeyPath, in root: TableNode
    ) throws(TOMLParseError) {
        var table = root
        let count = path.count
        var i = 0
        while i < count - 1 {
            let key = path.component(i)
            switch table.children[key] {
            case nil:
                let node = TableNode()
                node.dotted = true
                table.add(key, .table(node))
                table = node
            case .table(let node)?:
                guard node.dotted else {
                    throw fail(
                        .duplicateDefinition,
                        "cannot extend table '\(key)' using dotted keys: it is already defined",
                        at: path.start)
                }
                table = node
            default:
                throw fail(
                    .duplicateDefinition, "key '\(key)' is already defined", at: path.start)
            }
            i += 1
        }
        let key = path.last
        guard table.children[key] == nil else {
            throw fail(.duplicateDefinition, "key '\(key)' is already defined", at: path.start)
        }
        table.add(key, .value(value))
    }

    // MARK: Keys

    mutating func parseKeyPath() throws(TOMLParseError) -> KeyPath {
        let start = pos
        var path = KeyPath(first: try parseSimpleKey(), start: start)
        while true {
            skipBlanks()
            guard !atEnd, buf[pos] == UInt8(ascii: ".") else { break }
            pos += 1
            skipBlanks()
            path.rest.append(try parseSimpleKey())
        }
        return path
    }

    mutating func parseSimpleKey() throws(TOMLParseError) -> String {
        guard !atEnd else { throw fail(.unexpectedEndOfInput, "expected a key") }
        let first = buf[pos]
        if first == UInt8(ascii: "\"") {
            if peek(1) == first, peek(2) == first {
                throw fail(.invalidKey, "keys cannot be multi-line strings")
            }
            return try parseBasicString()
        }
        if first == UInt8(ascii: "'") {
            if peek(1) == first, peek(2) == first {
                throw fail(.invalidKey, "keys cannot be multi-line strings")
            }
            return try parseLiteralString()
        }
        let start = pos
        while pos < buf.count {
            let b = buf[pos]
            if isBareKeyByte(b) {
                pos += 1
            } else {
                break
            }
        }
        guard pos > start else {
            throw fail(.invalidKey, "expected a key")
        }
        return makeString(start, pos)
    }

    @inline(__always) func isBareKeyByte(_ b: UInt8) -> Bool {
        (b >= 0x61 && b <= 0x7A) || (b >= 0x41 && b <= 0x5A) || (b >= 0x30 && b <= 0x39)
            || b == 0x5F || b == 0x2D
    }

    @inline(__always) func makeString(_ start: Int, _ end: Int) -> String {
        String(decoding: UnsafeBufferPointer(rebasing: buf[start..<end]), as: UTF8.self)
    }

    // MARK: Values

    mutating func parseValue() throws(TOMLParseError) -> TOMLValue {
        guard !atEnd else { throw fail(.unexpectedEndOfInput, "expected a value") }
        switch buf[pos] {
        case UInt8(ascii: "\""):
            if peek(1) == 0x22, peek(2) == 0x22 { return .string(try parseMultilineBasicString()) }
            return .string(try parseBasicString())
        case UInt8(ascii: "'"):
            if peek(1) == 0x27, peek(2) == 0x27 { return .string(try parseMultilineLiteralString()) }
            return .string(try parseLiteralString())
        case UInt8(ascii: "["):
            return try parseArray()
        case UInt8(ascii: "{"):
            return try parseInlineTable()
        default:
            return try parseScalar()
        }
    }

    mutating func parseArray() throws(TOMLParseError) -> TOMLValue {
        depth += 1
        defer { depth -= 1 }
        guard depth <= maxDepth else {
            throw fail(.nestingTooDeep, "arrays are nested too deeply")
        }
        pos += 1
        var items: [TOMLValue] = []
        while true {
            try skipTrivia()
            guard !atEnd else { throw fail(.unexpectedEndOfInput, "unterminated array") }
            if buf[pos] == UInt8(ascii: "]") {
                pos += 1
                return .array(items)
            }
            items.append(try parseValue())
            try skipTrivia()
            guard !atEnd else { throw fail(.unexpectedEndOfInput, "unterminated array") }
            switch buf[pos] {
            case UInt8(ascii: ","): pos += 1
            case UInt8(ascii: "]"):
                pos += 1
                return .array(items)
            default:
                throw fail(.unexpectedToken, "expected ',' or ']' in array")
            }
        }
    }

    /// Whitespace inside inline tables; 1.1 additionally allows newlines and comments.
    mutating func skipInlineTableTrivia() throws(TOMLParseError) {
        if v11 { try skipTrivia() } else { skipBlanks() }
    }

    mutating func parseInlineTable() throws(TOMLParseError) -> TOMLValue {
        depth += 1
        defer { depth -= 1 }
        guard depth <= maxDepth else {
            throw fail(.nestingTooDeep, "inline tables are nested too deeply")
        }
        pos += 1
        let table = TableNode()
        table.explicit = true
        try skipInlineTableTrivia()
        guard !atEnd else { throw fail(.unexpectedEndOfInput, "unterminated inline table") }
        if buf[pos] == UInt8(ascii: "}") {
            pos += 1
            return .table(TOMLTable())
        }
        while true {
            try parseKeyValue(into: table)
            try skipInlineTableTrivia()
            guard !atEnd else { throw fail(.unexpectedEndOfInput, "unterminated inline table") }
            switch buf[pos] {
            case UInt8(ascii: ","):
                pos += 1
                try skipInlineTableTrivia()
                guard !atEnd else {
                    throw fail(.unexpectedEndOfInput, "unterminated inline table")
                }
                if buf[pos] == UInt8(ascii: "}") {
                    guard v11 else {
                        throw fail(
                            .unexpectedToken,
                            "trailing commas in inline tables require TOML 1.1")
                    }
                    pos += 1
                    return .table(table.toTable())
                }
            case UInt8(ascii: "}"):
                pos += 1
                return .table(table.toTable())
            default:
                throw fail(.unexpectedToken, "expected ',' or '}' in inline table")
            }
        }
    }

    // MARK: Strings

    @inline(__always) func isForbiddenControl(_ b: UInt8) -> Bool {
        (b < 0x20 && b != 0x09) || b == 0x7F
    }

    mutating func parseLiteralString() throws(TOMLParseError) -> String {
        pos += 1
        let start = pos
        while pos < buf.count {
            let b = buf[pos]
            if b == 0x27 {
                let s = makeString(start, pos)
                pos += 1
                return s
            }
            if isForbiddenControl(b) {
                throw fail(.unexpectedToken, b == 0x0A || b == 0x0D
                    ? "newlines are not allowed in single-line strings"
                    : "control character is not allowed in a string")
            }
            pos += 1
        }
        throw fail(.unexpectedEndOfInput, "unterminated literal string")
    }

    mutating func parseBasicString() throws(TOMLParseError) -> String {
        pos += 1
        let start = pos
        // Fast path: no escapes.
        while pos < buf.count {
            let b = buf[pos]
            if b == 0x22 {
                let s = makeString(start, pos)
                pos += 1
                return s
            }
            if b == 0x5C { break }
            if isForbiddenControl(b) {
                throw fail(.unexpectedToken, b == 0x0A || b == 0x0D
                    ? "newlines are not allowed in single-line strings"
                    : "control character is not allowed in a string")
            }
            pos += 1
        }
        var out = [UInt8](UnsafeBufferPointer(rebasing: buf[start..<pos]))
        while pos < buf.count {
            let b = buf[pos]
            if b == 0x22 {
                pos += 1
                return String(decoding: out, as: UTF8.self)
            }
            if b == 0x5C {
                pos += 1
                try parseEscape(into: &out)
                continue
            }
            if isForbiddenControl(b) {
                throw fail(.unexpectedToken, b == 0x0A || b == 0x0D
                    ? "newlines are not allowed in single-line strings"
                    : "control character is not allowed in a string")
            }
            out.append(b)
            pos += 1
        }
        throw fail(.unexpectedEndOfInput, "unterminated string")
    }

    mutating func parseMultilineLiteralString() throws(TOMLParseError) -> String {
        pos += 3
        _ = consumeNewline()
        var out: [UInt8] = []
        while pos < buf.count {
            let b = buf[pos]
            if b == 0x27 {
                var run = 0
                while pos + run < buf.count, buf[pos + run] == 0x27 { run += 1 }
                if run >= 3 {
                    guard run <= 5 else {
                        throw fail(.unexpectedToken, "too many apostrophes in multi-line string", at: pos + 5)
                    }
                    out.append(contentsOf: repeatElement(0x27, count: run - 3))
                    pos += run
                    return String(decoding: out, as: UTF8.self)
                }
                out.append(contentsOf: repeatElement(0x27, count: run))
                pos += run
                continue
            }
            if b == 0x0D {
                guard peek(1) == 0x0A else {
                    throw fail(.unexpectedToken, "bare carriage return is not allowed in a string")
                }
                out.append(0x0A)
                pos += 2
                continue
            }
            if b == 0x0A {
                out.append(b)
                pos += 1
                continue
            }
            if isForbiddenControl(b) {
                throw fail(.unexpectedToken, "control character is not allowed in a string")
            }
            out.append(b)
            pos += 1
        }
        throw fail(.unexpectedEndOfInput, "unterminated multi-line literal string")
    }

    mutating func parseMultilineBasicString() throws(TOMLParseError) -> String {
        pos += 3
        _ = consumeNewline()
        var out: [UInt8] = []
        while pos < buf.count {
            let b = buf[pos]
            switch b {
            case 0x22:
                var run = 0
                while pos + run < buf.count, buf[pos + run] == 0x22 { run += 1 }
                if run >= 3 {
                    guard run <= 5 else {
                        throw fail(.unexpectedToken, "too many quotation marks in multi-line string", at: pos + 5)
                    }
                    out.append(contentsOf: repeatElement(0x22, count: run - 3))
                    pos += run
                    return String(decoding: out, as: UTF8.self)
                }
                out.append(contentsOf: repeatElement(0x22, count: run))
                pos += run
            case 0x5C:
                // Line-ending backslash: trim whitespace and newlines that follow.
                var look = pos + 1
                while look < buf.count, buf[look] == 0x20 || buf[look] == 0x09 { look += 1 }
                let atNewline =
                    look < buf.count
                    && (buf[look] == 0x0A || (buf[look] == 0x0D && look + 1 < buf.count && buf[look + 1] == 0x0A))
                if atNewline {
                    pos = look
                    while pos < buf.count {
                        let c = buf[pos]
                        if c == 0x20 || c == 0x09 || c == 0x0A {
                            pos += 1
                        } else if c == 0x0D, peek(1) == 0x0A {
                            pos += 2
                        } else {
                            break
                        }
                    }
                } else {
                    pos += 1
                    try parseEscape(into: &out)
                }
            case 0x0D:
                guard peek(1) == 0x0A else {
                    throw fail(.unexpectedToken, "bare carriage return is not allowed in a string")
                }
                out.append(0x0A)
                pos += 2
            case 0x0A:
                out.append(b)
                pos += 1
            default:
                if isForbiddenControl(b) {
                    throw fail(.unexpectedToken, "control character is not allowed in a string")
                }
                out.append(b)
                pos += 1
            }
        }
        throw fail(.unexpectedEndOfInput, "unterminated multi-line string")
    }

    @inline(__always) func hexValue(_ b: UInt8) -> UInt32? {
        switch b {
        case 0x30...0x39: UInt32(b - 0x30)
        case 0x41...0x46: UInt32(b - 0x41 + 10)
        case 0x61...0x66: UInt32(b - 0x61 + 10)
        default: nil
        }
    }

    /// Decodes an escape sequence; `pos` is just past the backslash.
    mutating func parseEscape(into out: inout [UInt8]) throws(TOMLParseError) {
        guard !atEnd else { throw fail(.unexpectedEndOfInput, "unterminated escape sequence") }
        let escapeStart = pos - 1
        let c = buf[pos]
        pos += 1
        switch c {
        case UInt8(ascii: "b"): out.append(0x08)
        case UInt8(ascii: "t"): out.append(0x09)
        case UInt8(ascii: "n"): out.append(0x0A)
        case UInt8(ascii: "f"): out.append(0x0C)
        case UInt8(ascii: "r"): out.append(0x0D)
        case UInt8(ascii: "\""): out.append(0x22)
        case UInt8(ascii: "\\"): out.append(0x5C)
        case UInt8(ascii: "e") where v11: out.append(0x1B)
        case UInt8(ascii: "x") where v11:
            try appendHexScalar(digits: 2, escapeStart: escapeStart, into: &out)
        case UInt8(ascii: "u"):
            try appendHexScalar(digits: 4, escapeStart: escapeStart, into: &out)
        case UInt8(ascii: "U"):
            try appendHexScalar(digits: 8, escapeStart: escapeStart, into: &out)
        default:
            throw fail(.invalidEscape, "invalid escape sequence", at: escapeStart)
        }
    }

    mutating func appendHexScalar(
        digits: Int, escapeStart: Int, into out: inout [UInt8]
    ) throws(TOMLParseError) {
        var value: UInt32 = 0
        for _ in 0..<digits {
            guard pos < buf.count, let digit = hexValue(buf[pos]) else {
                throw fail(.invalidEscape, "expected \(digits) hexadecimal digits", at: escapeStart)
            }
            value = value << 4 | digit
            pos += 1
        }
        guard Unicode.Scalar(value) != nil else {
            throw fail(.invalidUnicodeScalar, "escape is not a valid Unicode scalar value", at: escapeStart)
        }
        switch value {
        case ..<0x80:
            out.append(UInt8(value))
        case ..<0x800:
            out.append(UInt8(0xC0 | value >> 6))
            out.append(UInt8(0x80 | value & 0x3F))
        case ..<0x10000:
            out.append(UInt8(0xE0 | value >> 12))
            out.append(UInt8(0x80 | value >> 6 & 0x3F))
            out.append(UInt8(0x80 | value & 0x3F))
        default:
            out.append(UInt8(0xF0 | value >> 18))
            out.append(UInt8(0x80 | value >> 12 & 0x3F))
            out.append(UInt8(0x80 | value >> 6 & 0x3F))
            out.append(UInt8(0x80 | value & 0x3F))
        }
    }

    // MARK: Scalars (booleans, numbers, dates and times)

    @inline(__always) func isTokenByte(_ b: UInt8) -> Bool {
        (b >= 0x30 && b <= 0x39) || (b >= 0x61 && b <= 0x7A) || (b >= 0x41 && b <= 0x5A)
            || b == 0x5F || b == 0x2B || b == 0x2D || b == 0x2E || b == 0x3A
    }

    mutating func parseScalar() throws(TOMLParseError) -> TOMLValue {
        let start = pos
        while pos < buf.count, isTokenByte(buf[pos]) { pos += 1 }
        guard pos > start else {
            throw fail(.unexpectedToken, "expected a value")
        }
        // A date followed by a space and a digit is a date-time with a space separator.
        if pos - start == 10, buf[start + 4] == 0x2D, pos + 1 < buf.count, buf[pos] == 0x20,
            buf[pos + 1] >= 0x30, buf[pos + 1] <= 0x39
        {
            pos += 1
            while pos < buf.count, isTokenByte(buf[pos]) { pos += 1 }
        }

        let token = UnsafeBufferPointer(rebasing: buf[start..<pos])
        let first = token[0]

        switch first {
        case UInt8(ascii: "t"):
            if token.count == 4, token[1] == 0x72, token[2] == 0x75, token[3] == 0x65 { return .boolean(true) }
        case UInt8(ascii: "f"):
            if token.count == 5, token[1] == 0x61, token[2] == 0x6C, token[3] == 0x73, token[4] == 0x65 {
                return .boolean(false)
            }
        case UInt8(ascii: "i"), UInt8(ascii: "n"), UInt8(ascii: "+"), UInt8(ascii: "-"):
            if let special = parseSpecialFloat(token) { return special }
        default: break
        }

        if first >= 0x30 && first <= 0x39 {
            if token.count >= 3 && token[2] == 0x3A {
                return try parseTimeOnly(token, start: start)
            }
            if token.count >= 5 && token[4] == 0x2D {
                return try parseDateOrDateTime(token, start: start)
            }
        }
        if let number = try parseNumber(token, start: start) { return number }
        throw fail(.unexpectedToken, "invalid value", at: start)
    }

    func parseSpecialFloat(_ t: UnsafeBufferPointer<UInt8>) -> TOMLValue? {
        var i = 0
        var negative = false
        if t[0] == 0x2B || t[0] == 0x2D {
            negative = t[0] == 0x2D
            i = 1
        }
        guard t.count - i == 3 else { return nil }
        if t[i] == 0x69, t[i + 1] == 0x6E, t[i + 2] == 0x66 {
            return .float(negative ? -Double.infinity : Double.infinity)
        }
        if t[i] == 0x6E, t[i + 1] == 0x61, t[i + 2] == 0x6E {
            return .float(negative ? -Double.nan : Double.nan)
        }
        return nil
    }

    // MARK: Numbers

    mutating func parseNumber(
        _ t: UnsafeBufferPointer<UInt8>, start: Int
    ) throws(TOMLParseError) -> TOMLValue? {
        var i = 0
        var negative = false
        let signed = t[0] == 0x2B || t[0] == 0x2D
        if signed {
            negative = t[0] == 0x2D
            i = 1
        }
        guard i < t.count else { return nil }

        // Radix-prefixed integers.
        if !signed, t.count > 2, t[0] == 0x30 {
            let radix: UInt64?
            switch t[1] {
            case UInt8(ascii: "x"): radix = 16
            case UInt8(ascii: "o"): radix = 8
            case UInt8(ascii: "b"): radix = 2
            default: radix = nil
            }
            if let radix {
                var value: UInt64 = 0
                var previousWasDigit = false
                var j = 2
                while j < t.count {
                    let b = t[j]
                    if b == 0x5F {
                        guard previousWasDigit else {
                            throw fail(.invalidNumber, "misplaced underscore in number", at: start)
                        }
                        previousWasDigit = false
                        j += 1
                        continue
                    }
                    guard let digit = hexValue(b), UInt64(digit) < radix else {
                        throw fail(.invalidNumber, "invalid digit in number", at: start)
                    }
                    let (m, o1) = value.multipliedReportingOverflow(by: radix)
                    let (a, o2) = m.addingReportingOverflow(UInt64(digit))
                    guard !o1, !o2, a <= UInt64(Int64.max) else {
                        throw fail(.invalidNumber, "integer is out of range", at: start)
                    }
                    value = a
                    previousWasDigit = true
                    j += 1
                }
                guard previousWasDigit else {
                    throw fail(.invalidNumber, "misplaced underscore in number", at: start)
                }
                return .integer(Int64(value))
            }
        }

        // Decimal: scan integer part.
        let intStart = i
        var previousWasDigit = false
        var isFloat = false
        while i < t.count {
            let b = t[i]
            if b >= 0x30 && b <= 0x39 {
                previousWasDigit = true
            } else if b == 0x5F {
                guard previousWasDigit, i + 1 < t.count, t[i + 1] >= 0x30, t[i + 1] <= 0x39 else {
                    throw fail(.invalidNumber, "misplaced underscore in number", at: start)
                }
                previousWasDigit = false
            } else {
                break
            }
            i += 1
        }
        let intEnd = i
        guard intEnd > intStart else { return nil }
        // Leading zeros are not allowed.
        if t[intStart] == 0x30 && intEnd - intStart > 1 {
            throw fail(.invalidNumber, "leading zeros are not allowed", at: start)
        }

        var hasFraction = false
        var hasExponent = false
        if i < t.count, t[i] == 0x2E {
            isFloat = true
            hasFraction = true
            i += 1
            let fracStart = i
            var prev = false
            while i < t.count {
                let b = t[i]
                if b >= 0x30 && b <= 0x39 {
                    prev = true
                } else if b == 0x5F {
                    guard prev, i + 1 < t.count, t[i + 1] >= 0x30, t[i + 1] <= 0x39 else {
                        throw fail(.invalidNumber, "misplaced underscore in number", at: start)
                    }
                    prev = false
                } else {
                    break
                }
                i += 1
            }
            guard i > fracStart else {
                throw fail(.invalidNumber, "expected digits after the decimal point", at: start)
            }
        }
        if i < t.count, t[i] == 0x65 || t[i] == 0x45 {
            isFloat = true
            hasExponent = true
            i += 1
            if i < t.count, t[i] == 0x2B || t[i] == 0x2D { i += 1 }
            let expStart = i
            var prev = false
            while i < t.count {
                let b = t[i]
                if b >= 0x30 && b <= 0x39 {
                    prev = true
                } else if b == 0x5F {
                    guard prev, i + 1 < t.count, t[i + 1] >= 0x30, t[i + 1] <= 0x39 else {
                        throw fail(.invalidNumber, "misplaced underscore in number", at: start)
                    }
                    prev = false
                } else {
                    break
                }
                i += 1
            }
            guard i > expStart else {
                throw fail(.invalidNumber, "expected digits in the exponent", at: start)
            }
        }
        _ = (hasFraction, hasExponent)
        guard i == t.count else {
            throw fail(.invalidNumber, "invalid number", at: start)
        }

        if isFloat {
            var text = [UInt8]()
            text.reserveCapacity(t.count)
            for b in t where b != 0x5F { text.append(b) }
            guard let value = Double(String(decoding: text, as: UTF8.self)) else {
                throw fail(.invalidNumber, "invalid floating-point number", at: start)
            }
            return .float(value)
        }

        var magnitude: UInt64 = 0
        for j in intStart..<intEnd where t[j] != 0x5F {
            let (m, o1) = magnitude.multipliedReportingOverflow(by: 10)
            let (a, o2) = m.addingReportingOverflow(UInt64(t[j] - 0x30))
            guard !o1, !o2 else { throw fail(.invalidNumber, "integer is out of range", at: start) }
            magnitude = a
        }
        if negative {
            guard magnitude <= UInt64(Int64.max) + 1 else {
                throw fail(.invalidNumber, "integer is out of range", at: start)
            }
            return .integer(magnitude == UInt64(Int64.max) + 1 ? Int64.min : -Int64(magnitude))
        }
        guard magnitude <= UInt64(Int64.max) else {
            throw fail(.invalidNumber, "integer is out of range", at: start)
        }
        return .integer(Int64(magnitude))
    }

    // MARK: Dates and times

    @inline(__always) func digits(
        _ t: UnsafeBufferPointer<UInt8>, _ from: Int, _ count: Int
    ) -> Int? {
        guard from + count <= t.count else { return nil }
        var v = 0
        for k in from..<(from + count) {
            let b = t[k]
            guard b >= 0x30 && b <= 0x39 else { return nil }
            v = v * 10 + Int(b - 0x30)
        }
        return v
    }

    func parseDate(_ t: UnsafeBufferPointer<UInt8>, start: Int) throws(TOMLParseError) -> TOMLLocalDate {
        guard t.count >= 10, t[4] == 0x2D, t[7] == 0x2D,
            let year = digits(t, 0, 4), let month = digits(t, 5, 2), let day = digits(t, 8, 2)
        else {
            throw fail(.invalidDateTime, "invalid date", at: start)
        }
        let date = TOMLLocalDate(year: year, month: month, day: day)
        guard date.isValid else {
            throw fail(.invalidDateTime, "date is out of range", at: start)
        }
        return date
    }

    /// Parses `HH:MM[:SS[.fraction]]` starting at `from`; returns the time and the end index.
    func parseTime(
        _ t: UnsafeBufferPointer<UInt8>, from: Int, start: Int
    ) throws(TOMLParseError) -> (TOMLLocalTime, Int) {
        guard let hour = digits(t, from, 2), from + 2 < t.count, t[from + 2] == 0x3A,
            let minute = digits(t, from + 3, 2)
        else {
            throw fail(.invalidDateTime, "invalid time", at: start)
        }
        var i = from + 5
        var second = 0
        var nanosecond = 0
        if i < t.count, t[i] == 0x3A {
            guard let s = digits(t, i + 1, 2) else {
                throw fail(.invalidDateTime, "invalid time", at: start)
            }
            second = s
            i += 3
            if i < t.count, t[i] == 0x2E {
                i += 1
                var scale = 100_000_000
                let fracStart = i
                while i < t.count, t[i] >= 0x30, t[i] <= 0x39 {
                    nanosecond += Int(t[i] - 0x30) * scale
                    scale /= 10
                    i += 1
                }
                guard i > fracStart else {
                    throw fail(.invalidDateTime, "expected digits after the decimal point", at: start)
                }
            }
        } else if !v11 {
            throw fail(.invalidDateTime, "seconds are required in TOML 1.0 times", at: start)
        }
        let time = TOMLLocalTime(hour: hour, minute: minute, second: second, nanosecond: nanosecond)
        guard time.isValid else {
            throw fail(.invalidDateTime, "time is out of range", at: start)
        }
        return (time, i)
    }

    mutating func parseTimeOnly(
        _ t: UnsafeBufferPointer<UInt8>, start: Int
    ) throws(TOMLParseError) -> TOMLValue {
        let (time, end) = try parseTime(t, from: 0, start: start)
        guard end == t.count else {
            throw fail(.invalidDateTime, "invalid time", at: start)
        }
        return .localTime(time)
    }

    mutating func parseDateOrDateTime(
        _ t: UnsafeBufferPointer<UInt8>, start: Int
    ) throws(TOMLParseError) -> TOMLValue {
        let date = try parseDate(t, start: start)
        if t.count == 10 { return .localDate(date) }
        let separator = t[10]
        guard separator == 0x54 || separator == 0x74 || separator == 0x20 else {
            throw fail(.invalidDateTime, "invalid date-time", at: start)
        }
        let (time, end) = try parseTime(t, from: 11, start: start)
        if end == t.count {
            return .localDateTime(TOMLLocalDateTime(date: date, time: time))
        }
        var offset = 0
        if t[end] == 0x5A || t[end] == 0x7A {
            guard end + 1 == t.count else {
                throw fail(.invalidDateTime, "invalid date-time", at: start)
            }
        } else if t[end] == 0x2B || t[end] == 0x2D {
            guard end + 6 == t.count, t[end + 3] == 0x3A,
                let oh = digits(t, end + 1, 2), let om = digits(t, end + 4, 2),
                oh <= 23, om <= 59
            else {
                throw fail(.invalidDateTime, "invalid UTC offset", at: start)
            }
            offset = (oh * 60 + om) * (t[end] == 0x2D ? -1 : 1)
        } else {
            throw fail(.invalidDateTime, "invalid date-time", at: start)
        }
        return .offsetDateTime(TOMLOffsetDateTime(date: date, time: time, offsetMinutes: offset))
    }
}
