/// Any value that can appear in a TOML document.
public enum TOMLValue: Sendable {
    case string(String)
    case integer(Int64)
    case float(Double)
    case boolean(Bool)
    case offsetDateTime(TOMLOffsetDateTime)
    case localDateTime(TOMLLocalDateTime)
    case localDate(TOMLLocalDate)
    case localTime(TOMLLocalTime)
    case array([TOMLValue])
    case table(TOMLTable)
}

// MARK: - Equality

extension TOMLValue: Hashable {
    /// Structural equality. Floats compare bit-for-bit except that all NaNs are
    /// equal to each other, so `TOMLValue` is a well-behaved `Hashable`.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.string(let a), .string(let b)): a == b
        case (.integer(let a), .integer(let b)): a == b
        case (.float(let a), .float(let b)):
            (a.isNaN && b.isNaN) || (a == b && a.sign == b.sign)
        case (.boolean(let a), .boolean(let b)): a == b
        case (.offsetDateTime(let a), .offsetDateTime(let b)): a == b
        case (.localDateTime(let a), .localDateTime(let b)): a == b
        case (.localDate(let a), .localDate(let b)): a == b
        case (.localTime(let a), .localTime(let b)): a == b
        case (.array(let a), .array(let b)): a == b
        case (.table(let a), .table(let b)): a == b
        default: false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .string(let v): hasher.combine(0); hasher.combine(v)
        case .integer(let v): hasher.combine(1); hasher.combine(v)
        case .float(let v):
            hasher.combine(2)
            if v.isNaN { hasher.combine(0 as UInt64) } else { hasher.combine(v.bitPattern) }
        case .boolean(let v): hasher.combine(3); hasher.combine(v)
        case .offsetDateTime(let v): hasher.combine(4); hasher.combine(v)
        case .localDateTime(let v): hasher.combine(5); hasher.combine(v)
        case .localDate(let v): hasher.combine(6); hasher.combine(v)
        case .localTime(let v): hasher.combine(7); hasher.combine(v)
        case .array(let v): hasher.combine(8); hasher.combine(v)
        case .table(let v): hasher.combine(9); hasher.combine(v)
        }
    }
}

// MARK: - Typed accessors

extension TOMLValue {
    public var stringValue: String? {
        if case .string(let v) = self { v } else { nil }
    }
    public var integerValue: Int64? {
        if case .integer(let v) = self { v } else { nil }
    }
    /// The float payload. Integers are *not* implicitly converted.
    public var floatValue: Double? {
        if case .float(let v) = self { v } else { nil }
    }
    public var boolValue: Bool? {
        if case .boolean(let v) = self { v } else { nil }
    }
    public var offsetDateTimeValue: TOMLOffsetDateTime? {
        if case .offsetDateTime(let v) = self { v } else { nil }
    }
    public var localDateTimeValue: TOMLLocalDateTime? {
        if case .localDateTime(let v) = self { v } else { nil }
    }
    public var localDateValue: TOMLLocalDate? {
        if case .localDate(let v) = self { v } else { nil }
    }
    public var localTimeValue: TOMLLocalTime? {
        if case .localTime(let v) = self { v } else { nil }
    }
    public var arrayValue: [TOMLValue]? {
        if case .array(let v) = self { v } else { nil }
    }
    public var tableValue: TOMLTable? {
        if case .table(let v) = self { v } else { nil }
    }

    /// A short human-readable name of the value's type, e.g. `"integer"`.
    public var typeName: String {
        switch self {
        case .string: "string"
        case .integer: "integer"
        case .float: "float"
        case .boolean: "boolean"
        case .offsetDateTime: "offset date-time"
        case .localDateTime: "local date-time"
        case .localDate: "local date"
        case .localTime: "local time"
        case .array: "array"
        case .table: "table"
        }
    }

    /// Looks up `key` when this value is a table.
    public subscript(key: String) -> TOMLValue? {
        if case .table(let table) = self { table[key] } else { nil }
    }

    /// Looks up `index` when this value is an array; `nil` if out of bounds.
    public subscript(index: Int) -> TOMLValue? {
        if case .array(let array) = self, array.indices.contains(index) { array[index] } else { nil }
    }

    /// Follows a path of table keys, e.g. `value[path: "server", "port"]`.
    public subscript(path keys: String...) -> TOMLValue? {
        var current: TOMLValue = self
        for key in keys {
            guard let next = current[key] else { return nil }
            current = next
        }
        return current
    }
}

// MARK: - Literals

extension TOMLValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
}
extension TOMLValue: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int64) { self = .integer(value) }
}
extension TOMLValue: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) { self = .float(value) }
}
extension TOMLValue: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) { self = .boolean(value) }
}
extension TOMLValue: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: TOMLValue...) { self = .array(elements) }
}
extension TOMLValue: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, TOMLValue)...) {
        var table = TOMLTable(minimumCapacity: elements.count)
        for (key, value) in elements { table[key] = value }
        self = .table(table)
    }
}

extension TOMLValue: CustomStringConvertible {
    public var description: String {
        switch self {
        case .string(let v): v.debugDescription
        case .integer(let v): String(v)
        case .float(let v): TOMLSerializer.formatFloat(v)
        case .boolean(let v): String(v)
        case .offsetDateTime(let v): v.description
        case .localDateTime(let v): v.description
        case .localDate(let v): v.description
        case .localTime(let v): v.description
        case .array(let v): "[" + v.map(\.description).joined(separator: ", ") + "]"
        case .table(let v): v.description
        }
    }
}
