import TOMLCore

// `Codable` for the dynamic value model. The TOML encoder and decoder map these
// types natively; the conformances below make them usable with other coders
// (for example `JSONEncoder`), where dates are represented as RFC 3339 strings.

extension TOMLTable: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        self.init(minimumCapacity: container.allKeys.count)
        for key in container.allKeys {
            self[key.stringValue] = try container.decode(TOMLValue.self, forKey: key)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        for (key, value) in self {
            try container.encode(value, forKey: AnyCodingKey(key))
        }
    }
}

extension TOMLValue: Codable {
    public init(from decoder: any Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: AnyCodingKey.self) {
            var table = TOMLTable(minimumCapacity: keyed.allKeys.count)
            for key in keyed.allKeys { table[key.stringValue] = try keyed.decode(TOMLValue.self, forKey: key) }
            self = .table(table)
            return
        }
        if var unkeyed = try? decoder.unkeyedContainer() {
            var items: [TOMLValue] = []
            while !unkeyed.isAtEnd { items.append(try unkeyed.decode(TOMLValue.self)) }
            self = .array(items)
            return
        }
        let single = try decoder.singleValueContainer()
        if let v = try? single.decode(Bool.self) {
            self = .boolean(v)
        } else if let v = try? single.decode(Int64.self) {
            self = .integer(v)
        } else if let v = try? single.decode(Double.self) {
            self = .float(v)
        } else {
            self = .string(try single.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .table(let table):
            try table.encode(to: encoder)
        case .array(let items):
            var container = encoder.unkeyedContainer()
            for item in items { try container.encode(item) }
        case .string(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v)
        case .integer(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v)
        case .float(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v)
        case .boolean(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v)
        case .offsetDateTime(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v.description)
        case .localDateTime(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v.description)
        case .localDate(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v.description)
        case .localTime(let v):
            var c = encoder.singleValueContainer()
            try c.encode(v.description)
        }
    }
}
