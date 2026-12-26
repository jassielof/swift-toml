import TOMLCore

/// Conversions between ``TOMLValue`` and the tagged JSON format used by
/// [toml-test](https://github.com/toml-lang/toml-test).
public enum TaggedJSON {
    public struct ConversionError: Error, CustomStringConvertible, Sendable {
        public var description: String
    }

    // MARK: TOML → JSON

    public static func encode(_ table: TOMLTable) -> JSON {
        .object(table.map { (key: $0.key, value: encode($0.value)) })
    }

    public static func encode(_ value: TOMLValue) -> JSON {
        func tagged(_ type: String, _ text: String) -> JSON {
            .object([(key: "type", value: .string(type)), (key: "value", value: .string(text))])
        }
        switch value {
        case .string(let v): return tagged("string", v)
        case .integer(let v): return tagged("integer", String(v))
        case .float(let v): return tagged("float", TOMLSerializer.formatFloat(v))
        case .boolean(let v): return tagged("bool", v ? "true" : "false")
        case .offsetDateTime(let v): return tagged("datetime", v.description)
        case .localDateTime(let v): return tagged("datetime-local", v.description)
        case .localDate(let v): return tagged("date-local", v.description)
        case .localTime(let v): return tagged("time-local", v.description)
        case .array(let items): return .array(items.map(encode))
        case .table(let table): return encode(table)
        }
    }

    // MARK: JSON → TOML

    public static func decodeTable(_ json: JSON) throws -> TOMLTable {
        guard case .object(let members) = json else {
            throw ConversionError(description: "top-level JSON value must be an object")
        }
        var table = TOMLTable(minimumCapacity: members.count)
        for member in members { table[member.key] = try decode(member.value) }
        return table
    }

    public static func decode(_ json: JSON) throws -> TOMLValue {
        switch json {
        case .array(let items):
            return .array(try items.map(decode))
        case .object(let members):
            var type: String?
            var text: String?
            if members.count == 2 {
                for m in members {
                    if m.key == "type", case .string(let s) = m.value { type = s }
                    if m.key == "value", case .string(let s) = m.value { text = s }
                }
            }
            guard let type, let text else { return .table(try decodeTable(json)) }
            return try scalar(type: type, text: text)
        default:
            throw ConversionError(description: "unexpected JSON value")
        }
    }

    private static func scalar(type: String, text: String) throws -> TOMLValue {
        switch type {
        case "string": return .string(text)
        case "bool":
            guard text == "true" || text == "false" else { throw ConversionError(description: "bad bool \(text)") }
            return .boolean(text == "true")
        case "integer":
            guard let v = Int64(text) else { throw ConversionError(description: "bad integer \(text)") }
            return .integer(v)
        case "float":
            switch text {
            case "inf", "+inf": return .float(.infinity)
            case "-inf": return .float(-.infinity)
            case "nan", "+nan": return .float(.nan)
            case "-nan": return .float(-.nan)
            default:
                guard let v = Double(text) else { throw ConversionError(description: "bad float \(text)") }
                return .float(v)
            }
        case "datetime", "datetime-local", "date-local", "time-local":
            // Reuse the TOML parser for date-time literals.
            guard let table = try? TOMLParser.parse("v = \(text)"), let value = table["v"] else {
                throw ConversionError(description: "bad \(type) \(text)")
            }
            return value
        default:
            throw ConversionError(description: "unknown type \(type)")
        }
    }
}
