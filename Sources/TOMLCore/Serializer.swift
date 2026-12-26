/// Options controlling ``TOMLSerializer``.
public struct TOMLSerializationOptions: Sendable, Hashable {
    /// Whether arrays of tables are written as `[[array.of.tables]]` sections
    /// (the default) or as inline arrays of inline tables.
    public var useArrayTableSyntax: Bool

    public init(useArrayTableSyntax: Bool = true) {
        self.useArrayTableSyntax = useArrayTableSyntax
    }
}

/// Writes ``TOMLTable`` values as TOML text.
///
/// The output is deterministic, valid TOML 1.0 (and therefore 1.1) that
/// parses back to an equal table. Entries appear in insertion order, with
/// plain values before sub-tables.
public enum TOMLSerializer {
    public static func serialize(
        _ table: TOMLTable,
        options: TOMLSerializationOptions = .init()
    ) throws(TOMLSerializationError) -> String {
        var writer = Writer(options: options)
        try writer.writeTable(table, path: [])
        return writer.output
    }

    // MARK: Shared formatting

    /// Formats a float using the shortest round-tripping representation.
    public static func formatFloat(_ value: Double) -> String {
        if value.isNaN { return value.sign == .minus ? "-nan" : "nan" }
        if value.isInfinite { return value < 0 ? "-inf" : "inf" }
        let text = value.description
        for byte in text.utf8 where byte == UInt8(ascii: ".") || byte == UInt8(ascii: "e") {
            return text
        }
        return text + ".0"
    }

    /// Whether `key` can be written without quotes.
    static func isBareKey(_ key: String) -> Bool {
        guard !key.isEmpty else { return false }
        for b in key.utf8 {
            let ok = (b >= 0x61 && b <= 0x7A) || (b >= 0x41 && b <= 0x5A) || (b >= 0x30 && b <= 0x39)
                || b == 0x5F || b == 0x2D
            if !ok { return false }
        }
        return true
    }

    static func formatKey(_ key: String) -> String {
        isBareKey(key) ? key : quote(key)
    }

    /// A basic (double-quoted) string with all required escapes.
    static func quote(_ string: String) -> String {
        var out = "\""
        out.reserveCapacity(string.utf8.count + 2)
        for scalar in string.unicodeScalars {
            switch scalar.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x09: out += "\\t"
            case 0x0A: out += "\\n"
            case 0x0C: out += "\\f"
            case 0x0D: out += "\\r"
            case 0..<0x20, 0x7F:
                let hex = String(scalar.value, radix: 16, uppercase: true)
                out += "\\u" + String(repeating: "0", count: 4 - hex.utf8.count) + hex
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
        return out
    }

    // MARK: Writer

    private struct Writer {
        var output = ""
        let options: TOMLSerializationOptions

        init(options: TOMLSerializationOptions) {
            self.options = options
        }

        func isArrayOfTables(_ value: TOMLValue) -> Bool {
            guard options.useArrayTableSyntax, case .array(let items) = value, !items.isEmpty else {
                return false
            }
            return items.allSatisfy { if case .table = $0 { true } else { false } }
        }

        mutating func writeTable(_ table: TOMLTable, path: [String]) throws(TOMLSerializationError) {
            // Plain values first.
            for (key, value) in table {
                if case .table = value { continue }
                if isArrayOfTables(value) { continue }
                output += formatKey(key)
                output += " = "
                try writeInline(value)
                output += "\n"
            }
            // Then sub-tables and arrays of tables.
            for (key, value) in table {
                let childPath = path + [key]
                switch value {
                case .table(let child):
                    let hasDirectValues = child.contains { entry in
                        if case .table = entry.value { return false }
                        return !isArrayOfTables(entry.value)
                    }
                    if hasDirectValues || child.isEmpty {
                        separate()
                        output += "[" + childPath.map(formatKey).joined(separator: ".") + "]\n"
                    }
                    try writeTable(child, path: childPath)
                case .array(let items) where isArrayOfTables(value):
                    for item in items {
                        guard case .table(let child) = item else { continue }
                        separate()
                        output += "[[" + childPath.map(formatKey).joined(separator: ".") + "]]\n"
                        try writeTable(child, path: childPath)
                    }
                default:
                    break
                }
            }
        }

        /// Ensures a blank line before a new section header.
        mutating func separate() {
            if !output.isEmpty && !output.hasSuffix("\n\n") { output += "\n" }
        }

        mutating func writeInline(_ value: TOMLValue) throws(TOMLSerializationError) {
            switch value {
            case .string(let s): output += quote(s)
            case .integer(let i): output += String(i)
            case .float(let d): output += formatFloat(d)
            case .boolean(let b): output += b ? "true" : "false"
            case .offsetDateTime(let v):
                guard v.date.isValid, v.time.isValid, abs(v.offsetMinutes) < 24 * 60 else {
                    throw .invalidDateTime(v.description)
                }
                output += v.description
            case .localDateTime(let v):
                guard v.date.isValid, v.time.isValid else { throw .invalidDateTime(v.description) }
                output += v.description
            case .localDate(let v):
                guard v.isValid else { throw .invalidDateTime(v.description) }
                output += v.description
            case .localTime(let v):
                guard v.isValid else { throw .invalidDateTime(v.description) }
                output += v.description
            case .array(let items):
                output += "["
                var first = true
                for item in items {
                    if !first { output += ", " }
                    first = false
                    try writeInline(item)
                }
                output += "]"
            case .table(let table):
                if table.isEmpty {
                    output += "{}"
                    return
                }
                output += "{ "
                var first = true
                for (key, v) in table {
                    if !first { output += ", " }
                    first = false
                    output += formatKey(key) + " = "
                    try writeInline(v)
                }
                output += " }"
            }
        }
    }
}

extension TOMLTable {
    /// Serializes the table as TOML text.
    public func serialized(
        options: TOMLSerializationOptions = .init()
    ) throws(TOMLSerializationError) -> String {
        try TOMLSerializer.serialize(self, options: options)
    }
}
